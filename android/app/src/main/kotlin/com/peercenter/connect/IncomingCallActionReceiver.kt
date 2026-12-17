package com.peercenter.connect

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles decline actions from fallback incoming-call notifications cleanly
 * when TelecomManager self-managed UI is unavailable.
 */
class IncomingCallActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_DECLINE_CALL = "com.peercenter.connect.ACTION_DECLINE_CALL"
        const val EXTRA_CALL_ID = "callId"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_DECLINE_CALL) return
        val callId = intent.getStringExtra(EXTRA_CALL_ID).orEmpty()
        if (callId.isBlank()) return

        PeerCenterConnectionService.cancelCall(callId)
        BaresipEngine.rejectCall(callId)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(callId.hashCode())
        BaresipEngine.onNativeEvent("call_closed", callId, "", "", "declined")
    }
}
