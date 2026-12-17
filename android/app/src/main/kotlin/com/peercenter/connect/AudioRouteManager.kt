package com.peercenter.connect

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper

class AudioRouteManager(context: Context) {
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var focusRequest: AudioFocusRequest? = null
    private var currentRoute: String = "earpiece"
    private var activeBluetoothDeviceId: Int? = null
    private var activeBluetoothDeviceName: String? = null
    private var deviceCallbackRegistered = false

    fun registerDeviceWatcher(onChanged: (List<Map<String, Any>>) -> Unit) {
        if (deviceCallbackRegistered) return
        deviceCallbackRegistered = true
        audioManager.registerAudioDeviceCallback(object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
                onChanged(getConnectedBluetoothDevices())
            }

            override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
                onChanged(getConnectedBluetoothDevices())
            }
        }, Handler(Looper.getMainLooper()))
    }

    fun getConnectedBluetoothDevices(): List<Map<String, Any>> {
        val seenIds = HashSet<Int>()
        val result = ArrayList<Map<String, Any>>()

        val devices: List<AudioDeviceInfo> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            audioManager.availableCommunicationDevices
        } else {
            audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).toList()
        }

        for (d in devices) {
            val isBt = d.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && d.type == AudioDeviceInfo.TYPE_BLE_HEADSET)
            if (!isBt || !seenIds.add(d.id)) continue

            val label = d.productName?.toString()?.takeIf { it.isNotBlank() } ?: "Bluetooth Headset"
            val isActive = currentRoute == "bluetooth" &&
                (activeBluetoothDeviceId == null || activeBluetoothDeviceId == d.id)
            result.add(
                mapOf(
                    "id" to d.id.toString(),
                    "name" to label,
                    "isActive" to isActive
                )
            )
        }
        return result
    }

    fun activateCallAudio() {
        audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build()
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(attrs)
                .build()
            focusRequest = req
            audioManager.requestAudioFocus(req)
        } else {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                null,
                AudioManager.STREAM_VOICE_CALL,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
            )
        }
        setRoute(currentRoute, activeBluetoothDeviceId)
    }

    fun releaseCallAudio() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            audioManager.clearCommunicationDevice()
        } else {
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = false
            @Suppress("DEPRECATION")
            audioManager.stopBluetoothSco()
            @Suppress("DEPRECATION")
            audioManager.isBluetoothScoOn = false
        }
        audioManager.mode = AudioManager.MODE_NORMAL
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
        } else {
            @Suppress("DEPRECATION")
            audioManager.abandonAudioFocus(null)
        }
        currentRoute = "earpiece"
        activeBluetoothDeviceId = null
        activeBluetoothDeviceName = null
    }

    fun setRoute(route: String, deviceId: Int? = null): Pair<String, String?> {
        currentRoute = route
        if (route != "bluetooth") {
            activeBluetoothDeviceId = null
            activeBluetoothDeviceName = null
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val devices = audioManager.availableCommunicationDevices
            val match = when (route) {
                "speaker" -> devices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                "bluetooth" -> {
                    val btList = devices.filter {
                        it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                            it.type == AudioDeviceInfo.TYPE_BLE_HEADSET
                    }
                    val chosen = if (deviceId != null) {
                        btList.firstOrNull { it.id == deviceId } ?: btList.firstOrNull()
                    } else {
                        btList.firstOrNull()
                    }
                    activeBluetoothDeviceId = chosen?.id
                    activeBluetoothDeviceName = chosen?.productName?.toString()?.takeIf { it.isNotBlank() }
                    chosen
                }
                else -> devices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE }
            }

            if (match != null) {
                audioManager.setCommunicationDevice(match)
            } else if (route == "earpiece") {
                audioManager.clearCommunicationDevice()
            } else if (route == "bluetooth") {
                currentRoute = "earpiece"
                audioManager.clearCommunicationDevice()
            }
        } else {
            when (route) {
                "speaker" -> {
                    @Suppress("DEPRECATION")
                    audioManager.stopBluetoothSco()
                    @Suppress("DEPRECATION")
                    audioManager.isBluetoothScoOn = false
                    @Suppress("DEPRECATION")
                    audioManager.isSpeakerphoneOn = true
                }
                "bluetooth" -> {
                    val btDevices = getConnectedBluetoothDevices()
                    if (btDevices.isEmpty()) {
                        currentRoute = "earpiece"
                        @Suppress("DEPRECATION")
                        audioManager.isSpeakerphoneOn = false
                    } else {
                        val chosen = btDevices.firstOrNull {
                            deviceId == null || it["id"] == deviceId.toString()
                        } ?: btDevices.first()
                        activeBluetoothDeviceId = (chosen["id"] as? String)?.toIntOrNull()
                        activeBluetoothDeviceName = chosen["name"] as? String
                        @Suppress("DEPRECATION")
                        audioManager.isSpeakerphoneOn = false
                        @Suppress("DEPRECATION")
                        audioManager.startBluetoothSco()
                        @Suppress("DEPRECATION")
                        audioManager.isBluetoothScoOn = true
                    }
                }
                else -> {
                    @Suppress("DEPRECATION")
                    audioManager.stopBluetoothSco()
                    @Suppress("DEPRECATION")
                    audioManager.isBluetoothScoOn = false
                    @Suppress("DEPRECATION")
                    audioManager.isSpeakerphoneOn = false
                }
            }
        }
        return Pair(currentRoute, activeBluetoothDeviceName)
    }

    fun getCurrentRoute(): String = currentRoute
}
