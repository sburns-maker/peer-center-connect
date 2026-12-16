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
        var eventSink: EventChannel.EventSink? = null
    }

    private lateinit var phoneAccountHandle: PhoneAccountHandle

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerTelecomAccount()

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "register" -> {
                        // In production native build: initialize Baresip UA over TLS (port 5061)
                        // with RFC 3840 mobility=true contact parameter for Wazo.
                        eventSink?.success(mapOf("type" to "registration", "state" to "registered"))
                        result.success(null)
                    }
                    "unregister" -> {
                        eventSink?.success(mapOf("type" to "registration", "state" to "unregistered"))
                        result.success(null)
                    }
                    "placeCall" -> {
                        val destination = call.argument<String>("destination") ?: ""
                        val displayName = call.argument<String>("displayName") ?: destination
                        val callId = "call-${System.currentTimeMillis()}"
                        placeTelecomOutgoingCall(callId, destination, displayName)
                        result.success(callId)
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
                        result.success(null)
                    }
                    "answerCall", "rejectCall", "hangupCall",
                    "toggleMute", "setHold", "setAudioRoute",
                    "sendDtmf", "blindTransfer", "attendedTransfer",
                    "networkChanged" -> {
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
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
        val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        val extras = Bundle().apply {
            putParcelable(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, phoneAccountHandle)
            putString("callId", callId)
            putString("displayName", displayName)
        }
        telecomManager.placeCall(Uri.fromParts("sip", destination, null), extras)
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
