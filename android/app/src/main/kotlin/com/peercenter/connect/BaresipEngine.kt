package com.peercenter.connect

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.security.KeyStore

object BaresipEngine {
    init {
        System.loadLibrary("peercenter_sip")
    }

    private const val TAG = "PeerCenterBaresip"
    private const val PREFS_NAME = "pcc_native_sip_prefs"
    private val mainHandler = Handler(Looper.getMainLooper())
    private var initialized = false
    private var networkCallbackRegistered = false
    private var audioRouteManager: AudioRouteManager? = null
    private var proximityController: ProximitySensorController? = null
    private var reconnectAttempt = 0
    private var appContextRef: Context? = null

    @Volatile
    var eventSink: EventChannel.EventSink? = null

    private external fun nativeGetEngineInfo(): String
    private external fun nativeInit(caBundlePath: String, configDir: String): Int
    private external fun nativeShutdown()
    private external fun nativeRegister(
        domain: String,
        port: Int,
        transport: String,
        username: String,
        password: String,
        displayName: String,
        mobility: Boolean
    ): Int
    private external fun nativeUnregister()
    private external fun nativePlaceCall(destination: String): String
    private external fun nativeAnswerCall(callId: String): Int
    private external fun nativeRejectCall(callId: String)
    private external fun nativeHangupCall(callId: String)
    private external fun nativeSetMute(callId: String, muted: Boolean)
    private external fun nativeSetHold(callId: String, held: Boolean): Int
    private external fun nativeSendDtmf(callId: String, digit: Char): Int
    private external fun nativeBlindTransfer(callId: String, target: String): Int
    private external fun nativeAttendedTransfer(primaryCallId: String, consultCallId: String): Int
    private external fun nativeNetworkChanged(hasConnectivity: Boolean)

    private val reconnectRunnable = Runnable {
        val ctx = appContextRef ?: return@Runnable
        registerFromStoredCredentials(ctx)
    }

    @Synchronized
    fun ensureInitialized(context: Context): Int {
        val appCtx = context.applicationContext
        appContextRef = appCtx
        if (audioRouteManager == null) {
            audioRouteManager = AudioRouteManager(appCtx).apply {
                registerDeviceWatcher { devices ->
                    emitToFlutter(mapOf("type" to "bluetooth_devices_changed", "devices" to devices))
                }
            }
        }
        if (proximityController == null) {
            proximityController = ProximitySensorController(appCtx)
        }
        if (initialized) return 0

        val caFile = exportAndroidCaBundle(appCtx)
        val cfgDir = File(appCtx.filesDir, "baresip").apply { mkdirs() }
        val err = nativeInit(caFile.absolutePath, cfgDir.absolutePath)
        if (err == 0) {
            initialized = true
            registerConnectivityWatcher(appCtx)
        } else {
            Log.w(TAG, "Baresip nativeInit returned $err")
        }
        return err
    }

    fun getEngineInfo(): String = nativeGetEngineInfo()

    fun register(
        context: Context,
        sipDomain: String,
        sipPort: Int,
        sipTransport: String,
        sipUsername: String,
        sipPassword: String,
        displayName: String,
        mobility: Boolean
    ): Int {
        val initErr = ensureInitialized(context)
        if (initErr != 0) return initErr

        reconnectAttempt = 0
        mainHandler.removeCallbacks(reconnectRunnable)
        saveSipCredentials(
            context.applicationContext,
            sipDomain, sipPort, sipTransport, sipUsername, sipPassword, displayName, mobility
        )

        return nativeRegister(
            sipDomain, sipPort, sipTransport, sipUsername, sipPassword, displayName, mobility
        )
    }

    fun registerFromStoredCredentials(context: Context): Int {
        val prefs = encryptedPrefs(context.applicationContext) ?: return -1
        val domain = prefs.getString("domain", null) ?: return -1
        val port = prefs.getInt("port", 5061)
        val transport = prefs.getString("transport", "tls") ?: "tls"
        val user = prefs.getString("user", null) ?: return -1
        val pass = prefs.getString("pass", null) ?: return -1
        val display = prefs.getString("display", "") ?: ""
        val mobility = prefs.getBoolean("mobility", true)

        val initErr = ensureInitialized(context)
        if (initErr != 0) return initErr
        return nativeRegister(domain, port, transport, user, pass, display, mobility)
    }

    fun unregister(context: Context) {
        mainHandler.removeCallbacks(reconnectRunnable)
        reconnectAttempt = 0
        clearSipCredentials(context.applicationContext)
        if (initialized) {
            nativeUnregister()
        }
        proximityController?.release()
        emitToFlutter(mapOf("type" to "registration", "state" to "unregistered"))
    }

    fun placeCall(context: Context, destination: String): String {
        ensureInitialized(context)
        audioRouteManager?.activateCallAudio()
        return nativePlaceCall(destination)
    }

    fun answerCall(callId: String): Int {
        audioRouteManager?.activateCallAudio()
        return nativeAnswerCall(callId)
    }

    fun rejectCall(callId: String) {
        nativeRejectCall(callId)
        proximityController?.setEnabled(false)
    }

    fun hangupCall(callId: String) {
        nativeHangupCall(callId)
        audioRouteManager?.releaseCallAudio()
        proximityController?.setEnabled(false)
    }

    fun setMute(callId: String, muted: Boolean) {
        nativeSetMute(callId, muted)
        emitToFlutter(mapOf("type" to "call_muted", "callId" to callId, "muted" to muted))
    }

    fun setHold(callId: String, held: Boolean): Int {
        val res = nativeSetHold(callId, held)
        if (res == 0) {
            if (held) proximityController?.setEnabled(false)
            emitToFlutter(
                mapOf("type" to if (held) "call_held" else "call_resumed", "callId" to callId)
            )
        }
        return res
    }

    fun getBluetoothDevices(context: Context): List<Map<String, Any>> {
        if (audioRouteManager == null) {
            ensureInitialized(context)
        }
        return audioRouteManager?.getConnectedBluetoothDevices() ?: emptyList()
    }

    fun setAudioRoute(route: String, deviceId: Int? = null): String {
        val (applied, deviceName) = audioRouteManager?.setRoute(route, deviceId) ?: Pair(route, null)
        if (applied != "earpiece") {
            proximityController?.setEnabled(false)
        }
        emitToFlutter(
            mapOf(
                "type" to "audio_route_changed",
                "route" to applied,
                "deviceName" to deviceName
            )
        )
        return applied
    }

    fun setProximityEnabled(enabled: Boolean) {
        proximityController?.setEnabled(enabled)
    }

    fun sendDtmf(callId: String, digit: String): Int {
        if (digit.isEmpty()) return -1
        return nativeSendDtmf(callId, digit[0])
    }

    fun blindTransfer(callId: String, target: String): Int =
        nativeBlindTransfer(callId, target)

    fun attendedTransfer(primaryCallId: String, consultCallId: String): Int =
        nativeAttendedTransfer(primaryCallId, consultCallId)

    fun notifyNetworkChanged(hasConnectivity: Boolean) {
        if (!initialized) return
        if (!hasConnectivity) {
            emitToFlutter(mapOf("type" to "registration", "state" to "reconnecting"))
        } else {
            reconnectAttempt = 0
        }
        nativeNetworkChanged(hasConnectivity)
    }

    private fun scheduleReconnect() {
        val ctx = appContextRef ?: return
        if (encryptedPrefs(ctx)?.getString("domain", null) == null) return
        reconnectAttempt = (reconnectAttempt + 1).coerceAtMost(5)
        val delayMs = (1000L shl reconnectAttempt).coerceAtMost(30_000L)
        mainHandler.removeCallbacks(reconnectRunnable)
        mainHandler.postDelayed(reconnectRunnable, delayMs)
    }

    @JvmStatic
    fun onNativeEvent(
        type: String,
        callId: String,
        remoteUri: String,
        displayName: String,
        detail: String
    ) {
        when (type) {
            "registering" -> emitToFlutter(mapOf("type" to "registration", "state" to "registering"))
            "register_ok" -> {
                reconnectAttempt = 0
                mainHandler.removeCallbacks(reconnectRunnable)
                emitToFlutter(mapOf("type" to "registration", "state" to "registered"))
            }
            "register_fail" -> {
                emitToFlutter(
                    mapOf("type" to "registration", "state" to "error", "detail" to detail)
                )
                scheduleReconnect()
            }
            "unregistering" -> emitToFlutter(
                mapOf("type" to "registration", "state" to "unregistered")
            )
            "call_closed" -> {
                audioRouteManager?.releaseCallAudio()
                proximityController?.setEnabled(false)
                PeerCenterConnectionService.finishCall(callId)
                emitToFlutter(
                    mapOf(
                        "type" to type,
                        "callId" to callId,
                        "remoteUri" to remoteUri,
                        "displayName" to displayName,
                        "detail" to detail
                    )
                )
            }
            "call_established" -> {
                audioRouteManager?.activateCallAudio()
                if (audioRouteManager?.getCurrentRoute() == "earpiece") {
                    proximityController?.setEnabled(true)
                }
                emitToFlutter(
                    mapOf(
                        "type" to type,
                        "callId" to callId,
                        "remoteUri" to remoteUri,
                        "displayName" to displayName,
                        "detail" to detail
                    )
                )
            }
            else -> emitToFlutter(
                mapOf(
                    "type" to type,
                    "callId" to callId,
                    "remoteUri" to remoteUri,
                    "displayName" to displayName,
                    "detail" to detail
                )
            )
        }
    }

    private fun emitToFlutter(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
        }
    }

    private fun registerConnectivityWatcher(context: Context) {
        if (networkCallbackRegistered) return
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        cm.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                notifyNetworkChanged(true)
            }

            override fun onLost(network: Network) {
                notifyNetworkChanged(false)
            }
        })
        networkCallbackRegistered = true
    }

    private fun exportAndroidCaBundle(context: Context): File {
        val outFile = File(context.filesDir, "ca-bundle.pem")
        val ks = KeyStore.getInstance("AndroidCAStore").apply { load(null, null) }
        outFile.bufferedWriter().use { writer ->
            val aliases = ks.aliases()
            while (aliases.hasMoreElements()) {
                val alias = aliases.nextElement()
                val cert = ks.getCertificate(alias) ?: continue
                val b64 = Base64.encodeToString(cert.encoded, Base64.DEFAULT)
                writer.write("-----BEGIN CERTIFICATE-----\n")
                writer.write(b64)
                if (!b64.endsWith("\n")) writer.write("\n")
                writer.write("-----END CERTIFICATE-----\n")
            }
        }
        return outFile
    }

    private fun encryptedPrefs(context: Context) = try {
        val masterKey = MasterKey.Builder(context)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        EncryptedSharedPreferences.create(
            context,
            PREFS_NAME,
            masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
        )
    } catch (_: Exception) {
        null
    }

    private fun saveSipCredentials(
        context: Context,
        domain: String,
        port: Int,
        transport: String,
        user: String,
        pass: String,
        display: String,
        mobility: Boolean
    ) {
        encryptedPrefs(context)?.edit()?.apply {
            putString("domain", domain)
            putInt("port", port)
            putString("transport", transport)
            putString("user", user)
            putString("pass", pass)
            putString("display", display)
            putBoolean("mobility", mobility)
            apply()
        }
    }

    private fun clearSipCredentials(context: Context) {
        encryptedPrefs(context)?.edit()?.clear()?.apply()
    }
}
