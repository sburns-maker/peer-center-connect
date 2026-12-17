package com.peercenter.connect

import android.content.Context
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import java.security.MessageDigest

/**
 * Manages Firebase Cloud Messaging initialization, encrypted device token caching,
 * token refresh forwarding, and privacy-safe status reporting without exposing raw tokens.
 */
object FcmTokenManager {
    private const val TAG = "PeerCenterFcm"
    private const val PREFS_NAME = "pcc_fcm_prefs"
    private const val KEY_FCM_TOKEN = "fcm_token"
    private const val KEY_PENDING_REVOCATION = "pending_revocation"

    @Synchronized
    fun initialize(context: Context): Boolean {
        val appCtx = context.applicationContext
        PeerCenterFirebaseService.ensureChannels(appCtx)
        return try {
            val existing = FirebaseApp.getApps(appCtx)
            val app = if (existing.isNotEmpty()) {
                existing.first()
            } else {
                FirebaseApp.initializeApp(appCtx)
            }
            if (app == null) {
                Log.w(TAG, "FirebaseApp is not configured in this build")
                return false
            }
            FirebaseMessaging.getInstance().isAutoInitEnabled = true
            true
        } catch (e: Exception) {
            Log.w(TAG, "Firebase initialization skipped: ${e.javaClass.simpleName}")
            false
        }
    }

    fun fetchToken(context: Context, onResult: (token: String?, error: String?) -> Unit) {
        val appCtx = context.applicationContext
        val cached = getCachedToken(appCtx)
        if (!initialize(appCtx)) {
            onResult(cached, "firebase_not_configured")
            return
        }
        try {
            FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
                if (task.isSuccessful) {
                    val token = task.result
                    if (!token.isNullOrBlank()) {
                        saveCachedToken(appCtx, token)
                        onResult(token, null)
                        return@addOnCompleteListener
                    }
                }
                val err = task.exception?.javaClass?.simpleName ?: "token_fetch_failed"
                Log.w(TAG, "FCM token fetch fallback ($err)")
                onResult(cached, err)
            }
        } catch (e: Exception) {
            onResult(cached, e.javaClass.simpleName)
        }
    }

    fun onTokenRefreshed(context: Context, token: String) {
        if (token.isBlank()) return
        val appCtx = context.applicationContext
        saveCachedToken(appCtx, token)
        BaresipEngine.onNativeEvent("fcm_token", "", "", "", token)
    }

    fun deleteToken(context: Context, onComplete: () -> Unit) {
        val appCtx = context.applicationContext
        clearCachedToken(appCtx)
        try {
            if (FirebaseApp.getApps(appCtx).isEmpty()) {
                onComplete()
                return
            }
            FirebaseMessaging.getInstance().deleteToken().addOnCompleteListener {
                onComplete()
            }
        } catch (_: Exception) {
            onComplete()
        }
    }

    fun markPendingRevocation(context: Context) {
        encryptedPrefs(context.applicationContext)?.edit()
            ?.putBoolean(KEY_PENDING_REVOCATION, true)
            ?.apply()
    }

    fun consumePendingRevocation(context: Context): Boolean {
        val prefs = encryptedPrefs(context.applicationContext) ?: return false
        val pending = prefs.getBoolean(KEY_PENDING_REVOCATION, false)
        if (pending) {
            prefs.edit().putBoolean(KEY_PENDING_REVOCATION, false).apply()
        }
        return pending
    }

    fun getStatus(context: Context): Map<String, Any> {
        val appCtx = context.applicationContext
        val configured = try {
            val apps = FirebaseApp.getApps(appCtx)
            if (apps.isNotEmpty()) true else FirebaseApp.initializeApp(appCtx) != null
        } catch (_: Exception) {
            false
        }
        val projectId = try {
            FirebaseApp.getApps(appCtx).firstOrNull()?.options?.projectId ?: ""
        } catch (_: Exception) {
            ""
        }
        val token = getCachedToken(appCtx)
        return mapOf(
            "configured" to configured,
            "projectId" to projectId,
            "hasToken" to !token.isNullOrBlank(),
            "tokenFingerprint" to tokenFingerprint(token),
        )
    }

    private fun tokenFingerprint(token: String?): String {
        if (token.isNullOrBlank()) return ""
        return try {
            val digest = MessageDigest.getInstance("SHA-256")
                .digest(token.toByteArray(Charsets.UTF_8))
            digest.take(6).joinToString("") { "%02x".format(it) }
        } catch (_: Exception) {
            ""
        }
    }

    private fun getCachedToken(context: Context): String? =
        encryptedPrefs(context)?.getString(KEY_FCM_TOKEN, null)?.takeIf { it.isNotBlank() }

    private fun saveCachedToken(context: Context, token: String) {
        encryptedPrefs(context)?.edit()?.putString(KEY_FCM_TOKEN, token)?.apply()
    }

    private fun clearCachedToken(context: Context) {
        encryptedPrefs(context)?.edit()?.remove(KEY_FCM_TOKEN)?.apply()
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
}
