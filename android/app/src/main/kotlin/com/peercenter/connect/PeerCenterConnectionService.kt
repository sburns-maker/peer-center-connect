package com.peercenter.connect

import android.net.Uri
import android.os.Build
import android.telecom.CallAudioState
import android.telecom.Connection
import android.telecom.ConnectionRequest
import android.telecom.ConnectionService
import android.telecom.DisconnectCause
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import java.util.concurrent.ConcurrentHashMap

class PeerCenterConnectionService : ConnectionService() {
    companion object {
        private val activeConnections = ConcurrentHashMap<String, PeerCenterConnection>()

        fun cancelCall(callId: String) {
            activeConnections.remove(callId)?.apply {
                setDisconnected(DisconnectCause(DisconnectCause.ANSWERED_ELSEWHERE))
                destroy()
            }
        }

        fun finishCall(callId: String) {
            activeConnections.remove(callId)?.apply {
                setDisconnected(DisconnectCause(DisconnectCause.REMOTE))
                destroy()
            }
        }
    }

    override fun onCreateIncomingConnection(
        connectionManagerPhoneAccount: PhoneAccountHandle,
        request: ConnectionRequest
    ): Connection {
        val callId = request.extras.getString("callId") ?: "inc-${System.currentTimeMillis()}"
        val callerNumber = request.extras.getString("callerNumber").orEmpty()
        val callerName = request.extras.getString("callerName")
            ?.takeIf { it.isNotBlank() }
            ?: "Incoming Business Call"

        return PeerCenterConnection(callId).apply {
            if (callerNumber.isNotBlank()) {
                setAddress(Uri.fromParts("tel", callerNumber, null), TelecomManager.PRESENTATION_ALLOWED)
            } else {
                setAddress(
                    Uri.fromParts("sip", "incoming@peercenter.connect", null),
                    TelecomManager.PRESENTATION_UNKNOWN
                )
            }
            setCallerDisplayName(callerName, TelecomManager.PRESENTATION_ALLOWED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                connectionProperties = Connection.PROPERTY_SELF_MANAGED
            }
            connectionCapabilities = Connection.CAPABILITY_HOLD or
                Connection.CAPABILITY_SUPPORT_HOLD or
                Connection.CAPABILITY_MUTE
            setRinging()
            activeConnections[callId] = this
        }
    }

    override fun onCreateOutgoingConnection(
        connectionManagerPhoneAccount: PhoneAccountHandle,
        request: ConnectionRequest
    ): Connection {
        val callId = request.extras.getString("callId") ?: "out-${System.currentTimeMillis()}"
        val displayName = request.extras.getString("displayName") ?: "Business Call"

        return PeerCenterConnection(callId).apply {
            setAddress(request.address, TelecomManager.PRESENTATION_ALLOWED)
            setCallerDisplayName(displayName, TelecomManager.PRESENTATION_ALLOWED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                connectionProperties = Connection.PROPERTY_SELF_MANAGED
            }
            connectionCapabilities = Connection.CAPABILITY_HOLD or
                Connection.CAPABILITY_SUPPORT_HOLD or
                Connection.CAPABILITY_MUTE
            setDialing()
            activeConnections[callId] = this
        }
    }

    inner class PeerCenterConnection(private val callId: String) : Connection() {
        override fun onAnswer() {
            BaresipEngine.answerCall(callId)
            setActive()
            BaresipEngine.onNativeEvent("call_answered", callId, "", "", "")
        }

        override fun onReject() {
            activeConnections.remove(callId)
            BaresipEngine.rejectCall(callId)
            setDisconnected(DisconnectCause(DisconnectCause.REJECTED))
            destroy()
            BaresipEngine.onNativeEvent("call_closed", callId, "", "", "rejected")
        }

        override fun onDisconnect() {
            activeConnections.remove(callId)
            BaresipEngine.hangupCall(callId)
            setDisconnected(DisconnectCause(DisconnectCause.LOCAL))
            destroy()
            BaresipEngine.onNativeEvent("call_closed", callId, "", "", "local_hangup")
        }

        override fun onHold() {
            BaresipEngine.setHold(callId, true)
            setOnHold()
        }

        override fun onUnhold() {
            BaresipEngine.setHold(callId, false)
            setActive()
        }

        override fun onPlayDtmfTone(c: Char) {
            BaresipEngine.sendDtmf(callId, c.toString())
        }

        @Suppress("DEPRECATION")
        override fun onCallAudioStateChanged(state: CallAudioState?) {
            val route = when (state?.route) {
                CallAudioState.ROUTE_SPEAKER -> "speaker"
                CallAudioState.ROUTE_BLUETOOTH -> "bluetooth"
                else -> "earpiece"
            }
            BaresipEngine.setAudioRoute(route)
        }
    }
}
