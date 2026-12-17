package com.peercenter.connect

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.io.FileOutputStream
import kotlin.math.PI
import kotlin.math.sin

/**
 * Plays authenticated Wazo voicemail recordings or a generated local demo WAV
 * clip when testing in Pilot Demo mode.
 */
class VoicemailAudioPlayer(private val context: Context) {
    private var player: MediaPlayer? = null
    private var currentId: String? = null
    private val handler = Handler(Looper.getMainLooper())
    @Volatile
    var eventSink: EventChannel.EventSink? = null

    private val progressTask = object : Runnable {
        override fun run() {
            val mp = player ?: return
            val id = currentId ?: return
            if (mp.isPlaying) {
                emit(
                    mapOf(
                        "type" to "progress",
                        "id" to id,
                        "positionMs" to mp.currentPosition,
                        "durationMs" to mp.duration.coerceAtLeast(1)
                    )
                )
                handler.postDelayed(this, 250L)
            }
        }
    }

    fun play(
        id: String,
        url: String?,
        headers: Map<String, String>?,
        isDemo: Boolean
    ) {
        stop()
        currentId = id
        val mp = MediaPlayer().apply {
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            setOnPreparedListener {
                it.start()
                emit(
                    mapOf(
                        "type" to "started",
                        "id" to id,
                        "durationMs" to it.duration.coerceAtLeast(1)
                    )
                )
                handler.post(progressTask)
            }
            setOnCompletionListener {
                handler.removeCallbacks(progressTask)
                emit(mapOf("type" to "completed", "id" to id))
                stop()
            }
            setOnErrorListener { _, what, extra ->
                handler.removeCallbacks(progressTask)
                emit(mapOf("type" to "error", "id" to id, "detail" to "$what/$extra"))
                stop()
                true
            }
        }

        player = mp
        if (isDemo || url.isNullOrBlank()) {
            val demoFile = ensureDemoVoicemailWav(context)
            mp.setDataSource(demoFile.absolutePath)
            mp.prepareAsync()
        } else {
            mp.setDataSource(context, android.net.Uri.parse(url), headers ?: emptyMap())
            mp.prepareAsync()
        }
    }

    fun stop() {
        handler.removeCallbacks(progressTask)
        val stoppedId = currentId
        currentId = null
        player?.let {
            try {
                if (it.isPlaying) it.stop()
            } catch (_: Exception) {
            }
            try {
                it.release()
            } catch (_: Exception) {
            }
        }
        player = null
        if (stoppedId != null) {
            emit(mapOf("type" to "stopped", "id" to stoppedId))
        }
    }

    private fun emit(payload: Map<String, Any?>) {
        handler.post {
            eventSink?.success(payload)
        }
    }

    private fun ensureDemoVoicemailWav(ctx: Context): File {
        val file = File(ctx.cacheDir, "demo_voicemail_tone.wav")
        if (file.exists() && file.length() > 1000) return file

        val sampleRate = 16000
        val seconds = 3
        val numSamples = sampleRate * seconds
        val pcm = ByteArray(numSamples * 2)
        for (i in 0 until numSamples) {
            val t = i.toDouble() / sampleRate
            // Pleasant soft chime + tone pulse simulating a demo voicemail recording
            val freq = if (t < 0.6) 523.25 else if (t < 1.2) 659.25 else 440.0
            val env = if ((t * 2).toInt() % 2 == 0) 0.25 else 0.08
            val sample = (sin(2.0 * PI * freq * t) * 32767.0 * env).toInt().toShort()
            pcm[i * 2] = (sample.toInt() and 0xFF).toByte()
            pcm[i * 2 + 1] = ((sample.toInt() shr 8) and 0xFF).toByte()
        }

        FileOutputStream(file).use { out ->
            val dataSize = pcm.size
            val chunkSize = 36 + dataSize
            fun intLe(v: Int) = byteArrayOf(
                (v and 0xFF).toByte(),
                ((v shr 8) and 0xFF).toByte(),
                ((v shr 16) and 0xFF).toByte(),
                ((v shr 24) and 0xFF).toByte()
            )
            fun shortLe(v: Int) = byteArrayOf(
                (v and 0xFF).toByte(),
                ((v shr 8) and 0xFF).toByte()
            )
            out.write("RIFF".toByteArray())
            out.write(intLe(chunkSize))
            out.write("WAVEfmt ".toByteArray())
            out.write(intLe(16))
            out.write(shortLe(1))
            out.write(shortLe(1))
            out.write(intLe(sampleRate))
            out.write(intLe(sampleRate * 2))
            out.write(shortLe(2))
            out.write(shortLe(16))
            out.write("data".toByteArray())
            out.write(intLe(dataSize))
            out.write(pcm)
        }
        return file
    }
}
