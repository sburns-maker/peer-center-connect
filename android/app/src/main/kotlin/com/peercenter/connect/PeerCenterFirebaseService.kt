package com.peercenter.connect

import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * Handles high-priority FCM v1 data messages from Wazo (wazo-webhookd):
 * - incoming_call: wakes Telecom ConnectionService & triggers ephemeral Baresip TLS REGISTER
 * - call_answered_elsewhere / call_cancel: dismisses ringing immediately to prevent ghost rings
 */
class PeerCenterFirebaseService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val eventType = data["event"] ?: return
        val callId = data["call_uuid"] ?: return

        when (eventType) {
            "incoming_call" -> {
                // Wake Baresip SIP TLS stack immediately with stored encrypted credentials
                BaresipEngine.registerFromStoredCredentials(applicationContext)

                val callerNumber = data["caller_number"] ?: "Unknown"
                val callerName = data["caller_name"] ?: callerNumber
                val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
                val handle = PhoneAccountHandle(
                    ComponentName(this, PeerCenterConnectionService::class.java),
                    "peer_center_connect"
                )
                val extras = Bundle().apply {
                    putString("callId", callId)
                    putString("callerNumber", callerNumber)
                    putString("callerName", callerName)
                }
                telecomManager.addNewIncomingCall(handle, extras)
            }
            "call_answered_elsewhere", "call_cancel" -> {
                PeerCenterConnectionService.cancelCall(callId)
                BaresipEngine.rejectCall(callId)
                BaresipEngine.onNativeEvent("call_closed", callId, "", "", eventType)
            }
        }
    }

    override fun onNewToken(token: String) {
        BaresipEngine.onNativeEvent("fcm_token", "", "", "", token)
    }
}
