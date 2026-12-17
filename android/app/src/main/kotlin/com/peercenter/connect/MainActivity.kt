package com.peercenter.connect

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.telecom.PhoneAccount
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        const val METHOD_CHANNEL = "com.peercenter.connect/sip"
        const val EVENT_CHANNEL = "com.peercenter.connect/sip_events"
        const val VOICEMAIL_METHOD_CHANNEL = "com.peercenter.connect/voicemail_audio"
        const val VOICEMAIL_EVENT_CHANNEL = "com.peercenter.connect/voicemail_audio_events"
        const val CONTACTS_METHOD_CHANNEL = "com.peercenter.connect/local_contacts"
    }

    private lateinit var phoneAccountHandle: PhoneAccountHandle
    private lateinit var voicemailPlayer: VoicemailAudioPlayer

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerTelecomAccount()
        FcmTokenManager.initialize(applicationContext)
        voicemailPlayer = VoicemailAudioPlayer(applicationContext)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    BaresipEngine.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    BaresipEngine.eventSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, VOICEMAIL_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    voicemailPlayer.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    voicemailPlayer.eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VOICEMAIL_METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "play" -> {
                        val id = call.argument<String>("id") ?: ""
                        val url = call.argument<String>("url")
                        val isDemo = call.argument<Boolean>("isDemo") ?: false
                        @Suppress("UNCHECKED_CAST")
                        val headers = call.argument<Map<String, String>>("headers")
                        voicemailPlayer.play(id, url, headers, isDemo)
                        result.success(null)
                    }
                    "stop" -> {
                        voicemailPlayer.stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONTACTS_METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLocalContacts" -> {
                        result.success(LocalContactsBridge.loadLocalContacts(applicationContext))
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getEngineInfo" -> {
                        result.success(BaresipEngine.getEngineInfo())
                    }
                    "register" -> {
                        val domain = call.argument<String>("sipDomain") ?: ""
                        val port = call.argument<Int>("sipPort") ?: 5061
                        val transport = call.argument<String>("sipTransport") ?: "tls"
                        val username = call.argument<String>("sipUsername") ?: ""
                        val password = call.argument<String>("sipPassword") ?: ""
                        val displayName = call.argument<String>("displayName") ?: ""
                        val mobility = call.argument<Boolean>("mobility") ?: true
                        val err = BaresipEngine.register(
                            applicationContext,
                            domain, port, transport, username, password, displayName, mobility
                        )
                        if (err == 0) {
                            result.success(null)
                        } else {
                            result.error("SIP_REGISTER_ERROR", "Baresip register error $err", null)
                        }
                    }
                    "unregister" -> {
                        BaresipEngine.unregister(applicationContext)
                        result.success(null)
                    }
                    "placeCall" -> {
                        val destination = call.argument<String>("destination") ?: ""
                        val displayName = call.argument<String>("displayName") ?: destination
                        val callId = BaresipEngine.placeCall(applicationContext, destination)
                        val resolvedId = if (callId.isNotEmpty()) callId else "call-${System.currentTimeMillis()}"
                        placeTelecomOutgoingCall(resolvedId, destination, displayName)
                        result.success(resolvedId)
                    }
                    "answerCall" -> {
                        val callId = call.argument<String>("callId") ?: ""
                        BaresipEngine.answerCall(callId)
                        result.success(null)
                    }
                    "rejectCall" -> {
                        val callId = call.argument<String>("callId") ?: ""
                        BaresipEngine.rejectCall(callId)
                        PeerCenterConnectionService.finishCall(callId)
                        result.success(null)
                    }
                    "hangupCall" -> {
                        val callId = call.argument<String>("callId") ?: ""
                        BaresipEngine.hangupCall(callId)
                        PeerCenterConnectionService.finishCall(callId)
                        result.success(null)
                    }
                    "toggleMute" -> {
                        val callId = call.argument<String>("callId") ?: ""
                        val muted = call.argument<Boolean>("muted") ?: false
                        BaresipEngine.setMute(callId, muted)
                        result.success(null)
                    }
                    "setHold" -> {
                        val callId = call.argument<String>("callId") ?: ""
                        val held = call.argument<Boolean>("held") ?: false
                        BaresipEngine.setHold(callId, held)
                        result.success(null)
                    }
                    "getBluetoothDevices" -> {
                        result.success(BaresipEngine.getBluetoothDevices(applicationContext))
                    }
                    "setAudioRoute" -> {
                        val route = call.argument<String>("route") ?: "earpiece"
                        val deviceId = call.argument<String>("deviceId")?.toIntOrNull()
                        BaresipEngine.setAudioRoute(route, deviceId)
                        result.success(null)
                    }
                    "setProximityEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        BaresipEngine.setProximityEnabled(enabled)
                        result.success(null)
                    }
                    "sendDtmf" -> {
                        val callId = call.argument<String>("callId") ?: ""
                        val digit = call.argument<String>("digit") ?: ""
                        BaresipEngine.sendDtmf(callId, digit)
                        result.success(null)
                    }
                    "blindTransfer" -> {
                        val callId = call.argument<String>("callId") ?: ""
                        val target = call.argument<String>("target") ?: ""
                        BaresipEngine.blindTransfer(callId, target)
                        result.success(null)
                    }
                    "attendedTransfer" -> {
                        val primary = call.argument<String>("primaryCallId") ?: ""
                        val consult = call.argument<String>("consultCallId") ?: ""
                        BaresipEngine.attendedTransfer(primary, consult)
                        result.success(null)
                    }
                    "mergeConference" -> {
                        // Resumes both calls cleanly; full 3-way mixing requires Wazo confd bridge.
                        val primary = call.argument<String>("primaryCallId") ?: ""
                        val secondary = call.argument<String>("secondaryCallId") ?: ""
                        if (primary.isNotEmpty()) BaresipEngine.setHold(primary, false)
                        if (secondary.isNotEmpty()) BaresipEngine.setHold(secondary, false)
                        result.success(null)
                    }
                    "handleIncomingPush" -> {
                        val callId = call.argument<String>("callId") ?: "call-${System.currentTimeMillis()}"
                        val callerNumber = call.argument<String>("callerNumber") ?: "Unknown"
                        val callerName = call.argument<String>("callerName") ?: callerNumber
                        reportIncomingTelecomCall(callId, callerNumber, callerName)
                        result.success(null)
                    }
                    "cancelCallAnsweredElsewhere" -> {
                        val callId = call.argument<String>("callId") ?: ""
                        PeerCenterConnectionService.cancelCall(callId)
                        BaresipEngine.rejectCall(callId)
                        result.success(null)
                    }
                    "networkChanged" -> {
                        val hasConnectivity = call.argument<Boolean>("hasConnectivity") ?: true
                        BaresipEngine.notifyNetworkChanged(hasConnectivity)
                        result.success(null)
                    }
                    "initFcm" -> {
                        FcmTokenManager.initialize(applicationContext)
                        result.success(FcmTokenManager.getStatus(applicationContext))
                    }
                    "getFcmToken" -> {
                        FcmTokenManager.fetchToken(applicationContext) { token, _ ->
                            result.success(token)
                        }
                    }
                    "deleteFcmToken" -> {
                        FcmTokenManager.deleteToken(applicationContext) {
                            result.success(null)
                        }
                    }
                    "getFcmStatus" -> {
                        result.success(FcmTokenManager.getStatus(applicationContext))
                    }
                    "consumePendingRevocation" -> {
                        result.success(FcmTokenManager.consumePendingRevocation(applicationContext))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        if (::voicemailPlayer.isInitialized) {
            voicemailPlayer.stop()
        }
        super.onDestroy()
    }

    private fun registerTelecomAccount() {
        val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        val componentName = ComponentName(this, PeerCenterConnectionService::class.java)
        phoneAccountHandle = PhoneAccountHandle(componentName, "peer_center_connect")
        val account = PhoneAccount.builder(phoneAccountHandle, "Peer Center Connect")
            .setCapabilities(PhoneAccount.CAPABILITY_SELF_MANAGED)
            .build()
        telecomManager.registerPhoneAccount(account)
    }

    private fun placeTelecomOutgoingCall(callId: String, destination: String, displayName: String) {
        try {
            val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
            val extras = Bundle().apply {
                putParcelable(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, phoneAccountHandle)
                putString("callId", callId)
                putString("displayName", displayName)
            }
            telecomManager.placeCall(Uri.fromParts("sip", destination, null), extras)
        } catch (_: SecurityException) {
            // Permission prompt handled in Flutter; Baresip call still executes directly.
        }
    }

    private fun reportIncomingTelecomCall(callId: String, callerNumber: String, callerName: String) {
        val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        val extras = Bundle().apply {
            putString("callId", callId)
            putString("callerNumber", callerNumber)
            putString("callerName", callerName)
        }
        telecomManager.addNewIncomingCall(phoneAccountHandle, extras)
    }
}
