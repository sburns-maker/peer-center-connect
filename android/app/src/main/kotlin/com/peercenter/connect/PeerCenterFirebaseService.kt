package com.peercenter.connect

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * Handles high-priority FCM v1 data messages from Wazo (wazo-webhookd):
 * - incoming_call: wakes Telecom ConnectionService & triggers ephemeral Baresip TLS REGISTER
 * - call_answered_elsewhere / call_cancel: dismisses ringing immediately to prevent ghost rings
 */
class PeerCenterFirebaseService : FirebaseMessagingService() {
    companion object {
        const val CHANNEL_INCOMING = "pcc_incoming_calls"
        const val CHANNEL_MISSED = "pcc_missed_calls"
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val eventType = data["event"] ?: return
        val callId = data["call_uuid"] ?: return

        ensureChannels()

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
                try {
                    telecomManager.addNewIncomingCall(handle, extras)
                } catch (_: SecurityException) {
                    showFullScreenIncomingFallback(callId, callerName, callerNumber)
                }
            }
            "call_answered_elsewhere", "call_cancel" -> {
                PeerCenterConnectionService.cancelCall(callId)
                BaresipEngine.rejectCall(callId)
                cancelIncomingNotification(callId)
                BaresipEngine.onNativeEvent("call_closed", callId, "", "", eventType)
            }
            "call_missed" -> {
                cancelIncomingNotification(callId)
                val callerName = data["caller_name"] ?: (data["caller_number"] ?: "Unknown")
                showMissedCallNotification(callId, callerName)
            }
        }
    }

    override fun onNewToken(token: String) {
        BaresipEngine.onNativeEvent("fcm_token", "", "", "", token)
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_INCOMING) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_INCOMING,
                    "Incoming Business Calls",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "High-priority alerts for incoming Peer Center Connect calls"
                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                }
            )
        }
        if (nm.getNotificationChannel(CHANNEL_MISSED) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_MISSED,
                    "Missed Calls",
                    NotificationManager.IMPORTANCE_DEFAULT
                )
            )
        }
    }

    private fun showFullScreenIncomingFallback(callId: String, callerName: String, callerNumber: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("callId", callId)
        }
        val pi = PendingIntent.getActivity(
            this,
            callId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val caller = Person.Builder().setName(callerName).build()
        val notification = NotificationCompat.Builder(this, CHANNEL_INCOMING)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Incoming business call")
            .setContentText("$callerName ($callerNumber)")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setFullScreenIntent(pi, true)
            .setStyle(NotificationCompat.CallStyle.forIncomingCall(caller, pi, pi))
            .setOngoing(true)
            .build()
        nm.notify(callId.hashCode(), notification)
    }

    private fun showMissedCallNotification(callId: String, callerName: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = NotificationCompat.Builder(this, CHANNEL_MISSED)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Missed business call")
            .setContentText("Missed call from $callerName")
            .setAutoCancel(true)
            .build()
        nm.notify(callId.hashCode() + 1, notification)
    }

    private fun cancelIncomingNotification(callId: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(callId.hashCode())
    }
}
