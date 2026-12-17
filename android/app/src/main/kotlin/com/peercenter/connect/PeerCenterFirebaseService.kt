package com.peercenter.connect

import android.app.Notification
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
 * Handles opaque high-priority FCM HTTP v1 data messages from Wazo / Peer Center HQ:
 * - incoming_call: wakes Telecom ConnectionService & triggers ephemeral Baresip TLS REGISTER
 *   without placing caller/participant PII in push payloads (SIP INVITE supplies caller ID).
 * - call_answered_elsewhere / call_cancel: dismisses ringing immediately to prevent ghost rings.
 * - call_missed / voicemail_new / device_revoked: privacy-preserving alerts and remote revocation.
 */
class PeerCenterFirebaseService : FirebaseMessagingService() {
    companion object {
        const val CHANNEL_INCOMING = "pcc_incoming_calls"
        const val CHANNEL_MISSED = "pcc_missed_calls"
        const val CHANNEL_VOICEMAIL = "pcc_voicemails"
        private const val MAX_RECENT_EVENTS = 64

        private val recentEventIds = LinkedHashSet<String>()

        fun isDuplicateEvent(eventId: String): Boolean {
            if (eventId.isBlank()) return false
            synchronized(recentEventIds) {
                if (recentEventIds.contains(eventId)) return true
                recentEventIds.add(eventId)
                while (recentEventIds.size > MAX_RECENT_EVENTS) {
                    val oldest = recentEventIds.iterator().next()
                    recentEventIds.remove(oldest)
                }
                return false
            }
        }

        fun ensureChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(CHANNEL_INCOMING) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL_INCOMING,
                        "Incoming Business Calls",
                        NotificationManager.IMPORTANCE_HIGH
                    ).apply {
                        description = "High-priority alerts for incoming Peer Center Connect calls"
                        lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                    }
                )
            }
            if (nm.getNotificationChannel(CHANNEL_MISSED) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL_MISSED,
                        "Missed Calls",
                        NotificationManager.IMPORTANCE_DEFAULT
                    ).apply {
                        lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                    }
                )
            }
            if (nm.getNotificationChannel(CHANNEL_VOICEMAIL) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL_VOICEMAIL,
                        "Voicemails",
                        NotificationManager.IMPORTANCE_DEFAULT
                    ).apply {
                        lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                    }
                )
            }
        }
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val eventType = data["event"] ?: return
        val eventId = data["event_id"] ?: ""
        if (isDuplicateEvent(eventId)) return

        val callId = data["call_id"] ?: data["call_uuid"] ?: ""
        ensureChannels(applicationContext)

        when (eventType) {
            "incoming_call" -> {
                if (callId.isBlank()) return
                // Wake Baresip SIP TLS stack immediately with stored encrypted credentials;
                // verified caller ID arrives over authenticated SIP INVITE.
                BaresipEngine.registerFromStoredCredentials(applicationContext)

                val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
                val handle = PhoneAccountHandle(
                    ComponentName(this, PeerCenterConnectionService::class.java),
                    "peer_center_connect"
                )
                val extras = Bundle().apply {
                    putString("callId", callId)
                    putString("callerNumber", "")
                    putString("callerName", "Incoming Business Call")
                }
                try {
                    telecomManager.addNewIncomingCall(handle, extras)
                } catch (_: SecurityException) {
                    showFullScreenIncomingFallback(callId)
                }
            }
            "call_answered_elsewhere", "call_cancel" -> {
                if (callId.isBlank()) return
                PeerCenterConnectionService.cancelCall(callId)
                BaresipEngine.rejectCall(callId)
                cancelIncomingNotification(callId)
                BaresipEngine.onNativeEvent("call_closed", callId, "", "", eventType)
            }
            "call_missed" -> {
                if (callId.isBlank()) return
                cancelIncomingNotification(callId)
                showMissedCallNotification(callId)
            }
            "voicemail_new" -> {
                showVoicemailNotification(eventId.ifBlank { callId.ifBlank { "vm" } })
            }
            "device_revoked" -> {
                BaresipEngine.unregister(applicationContext)
                FcmTokenManager.markPendingRevocation(applicationContext)
                FcmTokenManager.deleteToken(applicationContext) {}
                BaresipEngine.onNativeEvent("device_revoked", "", "", "", eventId)
            }
        }
    }

    override fun onNewToken(token: String) {
        FcmTokenManager.onTokenRefreshed(applicationContext, token)
    }

    private fun showFullScreenIncomingFallback(callId: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val answerIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("callId", callId)
        }
        val answerPi = PendingIntent.getActivity(
            this,
            callId.hashCode(),
            answerIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val declineIntent = Intent(this, IncomingCallActionReceiver::class.java).apply {
            action = IncomingCallActionReceiver.ACTION_DECLINE_CALL
            putExtra(IncomingCallActionReceiver.EXTRA_CALL_ID, callId)
        }
        val declinePi = PendingIntent.getBroadcast(
            this,
            callId.hashCode() + 100,
            declineIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val caller = Person.Builder().setName("Incoming Business Call").build()
        val notification = NotificationCompat.Builder(this, CHANNEL_INCOMING)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Incoming Business Call")
            .setContentText("Tap to answer in Peer Center Connect")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setFullScreenIntent(answerPi, true)
            .setStyle(NotificationCompat.CallStyle.forIncomingCall(caller, declinePi, answerPi))
            .setOngoing(true)
            .build()
        nm.notify(callId.hashCode(), notification)
    }

    private fun showMissedCallNotification(callId: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = NotificationCompat.Builder(this, CHANNEL_MISSED)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Missed business call")
            .setContentText("Open Peer Center Connect to view details")
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .build()
        nm.notify(callId.hashCode() + 1, notification)
    }

    private fun showVoicemailNotification(tagId: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = NotificationCompat.Builder(this, CHANNEL_VOICEMAIL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("New business voicemail")
            .setContentText("Open Peer Center Connect to listen")
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .build()
        nm.notify(tagId.hashCode() + 2, notification)
    }

    private fun cancelIncomingNotification(callId: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(callId.hashCode())
    }
}
