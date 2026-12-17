package com.peercenter.connect

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.provider.ContactsContract
import androidx.core.content.ContextCompat

/**
 * Reads local device contacts ONLY on-device when READ_CONTACTS has been granted.
 * Personal contacts are never transmitted to Peer Center HQ or Wazo servers.
 */
object LocalContactsBridge {
    fun loadLocalContacts(context: Context): List<Map<String, String>> {
        val granted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_CONTACTS
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) return emptyList()

        val results = ArrayList<Map<String, String>>()
        val seen = HashSet<String>()
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER
        )
        context.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            projection,
            null,
            null,
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} ASC"
        )?.use { cursor ->
            val idIdx = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.CONTACT_ID)
            val nameIdx = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            val numIdx = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
            while (cursor.moveToNext() && results.size < 250) {
                val cid = if (idIdx >= 0) cursor.getString(idIdx) ?: "" else ""
                val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: "" else ""
                val num = if (numIdx >= 0) cursor.getString(numIdx) ?: "" else ""
                if (name.isBlank() || num.isBlank()) continue
                val key = "$name|$num"
                if (!seen.add(key)) continue
                results.add(
                    mapOf(
                        "id" to "local-$cid-${results.size}",
                        "name" to name,
                        "number" to num
                    )
                )
            }
        }
        return results
    }
}
