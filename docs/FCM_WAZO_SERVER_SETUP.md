# Server-Side FCM HTTP v1 Integration Guide (`peer-center-connect` + Wazo)

This guide explains how to connect the free Spark-plan Firebase project **`peer-center-connect`** (Android app ID `com.peercenter.connect`) to your **existing Peer Center HQ and self-hosted Wazo infrastructure** without enabling Firebase Analytics, Authentication, Firestore, or paid cloud services, and without exposing participant or caller PII in push notifications.

---

## 1. Privacy Architecture (Zero-PII Opaque Push Payloads)

All push notifications sent through Google FCM are **high-priority data-only FCM HTTP v1 messages** with **no `notification` block** and **no caller, customer, or organization names/numbers**:

```json
{
  "message": {
    "token": "<device_fcm_token>",
    "android": { "priority": "high", "ttl": "30s" },
    "data": {
      "event": "incoming_call",
      "event_id": "9d8d3b28-7c18-4b7d-8f95-1c2a9b4321e0",
      "call_id": "wazo-sip-call-uuid",
      "tenant_ref": "t_7c9a12b4e5f60123",
      "ts": "1797458000"
    }
  }
}
```

Supported opaque `event` values handled by `PeerCenterFirebaseService.kt`:
- `incoming_call`: Wakes `BaresipEngine` over TLS (`sip_verify_server yes`) and triggers `TelecomManager.addNewIncomingCall(...)` with generic `"Incoming Business Call"` metadata. Verified caller ID arrives solely inside the authenticated TLS SIP `INVITE`.
- `call_answered_elsewhere` / `call_cancel`: Cancels Telecom ringing immediately (`DisconnectCause.ANSWERED_ELSEWHERE`) so Yealink desk-phone pickups never leave ghost rings.
- `call_missed`: Dismisses incoming ring alert and displays a generic `"Missed business call — Open Peer Center Connect to view details"` alert (`VISIBILITY_PRIVATE`).
- `voicemail_new`: Displays a generic `"New business voicemail — Open Peer Center Connect to listen"` alert (`VISIBILITY_PRIVATE`).
- `device_revoked`: Clears stored encrypted SIP credentials, deletes the device FCM token, and forces Flutter sign-out (`AuthService.handleRemoteRevocation()`).

---

## 2. Generate a Restricted Firebase Service Account Key (Free Spark Plan)

> **Never** store this JSON inside any Git repository (`*service-account*.json` and `android/app/google-services.json` are git-ignored). Keep it on your Peer Center HQ / staging host with `chmod 600`.

1. Open the Google Cloud / Firebase Console for project **`peer-center-connect`**:
   - Firebase Console -> **Project settings** -> **Cloud Messaging**: verify **Firebase Cloud Messaging API (V1)** is enabled (included free on the Spark plan).
   - Keep **Google Analytics**, **Firebase Authentication**, **Cloud Firestore**, and **Blaze billing** **disabled / not upgraded**.
2. Go to **Project settings -> Service accounts** (or Google Cloud IAM for `peer-center-connect`):
   - Create a dedicated service account (e.g., `pcc-fcm-relay@peer-center-connect.iam.gserviceaccount.com`) or select the Firebase Admin SDK account.
   - Restrict IAM roles to **`Firebase Cloud Messaging API Admin`** (or a custom role with only `cloudmessaging.messages.create`) rather than broad Owner/Editor roles when possible.
   - Create and download a JSON private key, then store it outside git on your HQ/Wazo relay server, e.g.:
     ```bash
     sudo install -d -m 700 /etc/peercenter/secrets
     sudo install -m 600 ~/Downloads/peer-center-connect-fcm-sa.json /etc/peercenter/secrets/fcm-v1-sa.json
     ```

---

## 3. Deploy the Opaque FCM HTTP v1 Relay on Peer Center HQ (`server/wazo/fcm_v1_relay.py`)

`server/wazo/fcm_v1_relay.py` provides:
- `ServiceAccountTokenProvider`: Signs RS256 OAuth2 JWT assertions for scope `https://www.googleapis.com/auth/firebase.messaging` and exchanges/caches short-lived OAuth2 access tokens from `https://oauth2.googleapis.com/token` (using Python stdlib + `cryptography` or system `openssl`).
- `translate_wazo_webhook_event(...)`: Converts Wazo `wazo-webhookd` JSON events into opaque event descriptors while **stripping all `caller_id_name`, `caller_id_num`, `peer_caller_id_name`, and `peer_caller_id_number` fields**.
- `verify_webhook_signature(...)`: Constant-time HMAC-SHA256 verification of incoming `wazo-webhookd` webhook calls.
- `FcmV1Client`: Sends payloads to `https://fcm.googleapis.com/v1/projects/peer-center-connect/messages:send` and invokes `on_unregistered_token` whenever Google returns HTTP `404` / `UNREGISTERED` so revoked or uninstalled devices are automatically pruned.

Required environment variables on your Peer Center HQ server (kept out of git):
```bash
export FCM_SERVICE_ACCOUNT_JSON_PATH=/etc/peercenter/secrets/fcm-v1-sa.json
export WAZO_WEBHOOK_HMAC_SECRET="<random-32-byte-hex>"
export TENANT_REF_SALT="<random-32-byte-hex>"
```

Peer Center HQ endpoints required for mobile token lifecycle:
- `POST /api/v1/mobile/devices/push-token`: stores `(tenant_id, user_id, device_id, platform, push_token)` and syncs with Wazo user UUID.
- `DELETE /api/v1/mobile/devices/push-token` and `POST /api/v1/mobile/auth/logout`: removes the device's FCM token immediately on sign-out or admin revocation.

---

## 4. Subscribe Staging Wazo (`wazo-webhookd` + `wazo-confd`)

Run [configure_mobile_push.sh.template](../../server/wazo/configure_mobile_push.sh.template) against an **isolated staging tenant only** (never production):

```bash
export WAZO_HOST="staging-wazo.yourdomain.example"
export WAZO_ADMIN_TOKEN="<wazo-auth-token>"
export WAZO_TENANT_UUID="<staging-tenant-uuid>"
export FIREBASE_PROJECT_ID="peer-center-connect"
export WEBHOOK_RELAY_URL="https://staging-hq.peercenterhq.com/api/v1/wazo/webhook/push"
export WEBHOOK_HMAC_SECRET="<same-secret-as-hq>"

./server/wazo/configure_mobile_push.sh.template
```

What this configures on staging Wazo:
1. `pcc_mobile_tls_srtp` PJSIP template in `wazo-confd` (`transport-tls`, `media_encryption=sdes`, `opus,ulaw,alaw`, `max_contacts=3`).
2. `wazo-webhookd` HTTP subscription forwarding `call_push_notification`, `call_push_notification_cancel`, `call_answered`, `call_ended`, and `user_voicemail_message_created` over HTTPS with TLS certificate verification enabled and `X-PCC-Webhook-Secret`.
3. Optionally (`FCM_SERVICE_ACCOUNT_JSON_PATH` set), updates `wazo-auth` `/0.1/external/mobile/config` if using Wazo's built-in sender instead of the HQ relay (note: verify Wazo's mobile push template does not inject caller PII if using Mode B).

---

## 5. End-to-End Verification Checklist (Staging Hardware)

1. Install `dist/peer-center-connect-arm64-v8a-release.apk` on the Samsung test phone (`adb install -r dist/peer-center-connect-arm64-v8a-release.apk`).
2. Sign in to the staging Peer Center HQ environment — the app automatically calls `initFcm` + `getFcmToken` and uploads the token to `/api/v1/mobile/devices/push-token` (and Wazo `/api/auth/0.1/users/me/external/mobile`).
3. Confirm in Peer Center HQ database/logs that a registration token exists for the test `device_id`.
4. Lock the Samsung phone screen, wait 60+ seconds (or swipe app from recents), and dial staging extension `9901` or the temporary Telnyx DID.
5. Verify:
   - `FcmV1Client` posts an opaque `incoming_call` message (inspect HQ relay logs: zero names or numbers).
   - Android Telecom wakes the lock screen within ~1–2 seconds and Baresip completes TLS `REGISTER` + `INVITE` + two-way SRTP audio.
   - Answering on a paired Yealink desk phone triggers `call_answered_elsewhere`, dismissing the Android ring immediately with no missed-call notification.
   - Signing out (`Sign Out & Revoke This Device`) deletes the local FCM token (`deleteFcmToken`) and clears server registration (`DELETE /api/v1/mobile/devices/push-token`).
