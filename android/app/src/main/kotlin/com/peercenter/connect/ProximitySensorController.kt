package com.peercenter.connect

import android.content.Context
import android.os.PowerManager

class ProximitySensorController(context: Context) {
    private val powerManager = context.getSystemService(Context.POWER_SERVICE) as PowerManager
    private var wakeLock: PowerManager.WakeLock? = null

    fun setEnabled(enabled: Boolean) {
        if (enabled) {
            if (!powerManager.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) {
                return
            }
            if (wakeLock == null) {
                wakeLock = powerManager.newWakeLock(
                    PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK,
                    "PeerCenterConnect:ProximityCallLock"
                )
            }
            wakeLock?.let {
                if (!it.isHeld) {
                    it.acquire(60 * 60 * 1000L)
                }
            }
        } else {
            wakeLock?.let {
                if (it.isHeld) {
                    it.release(PowerManager.RELEASE_FLAG_WAIT_FOR_NO_PROXIMITY)
                }
            }
        }
    }

    fun release() {
        setEnabled(false)
        wakeLock = null
    }
}
