# Backend Integration Contract — Peer Center HQ, Wazo & Telnyx

## 1. Infrastructure Topology
- **Peer Center HQ (`peercenterhq.com`)**: Multi-tenant organizational management, user authentication, tenant isolation, device enrollment/revocation, and administrative console.
- **Telnyx**: SIP trunking carrier providing DIDs/telephone numbers, PSTN termination/origination, outbound business Caller ID, E911 (when provisioned per DID/location), and future SMS/MMS.
- **Self-Hosted Wazo Platform**: Multi-tenant PBX/telephony engine (Asterisk `res_pjsip`, `wazo-auth`, `wazo-confd`, `wazo-calld`, `wazo-dird`, `wazo-call-logd`, `wazo-webhookd`) trunked to **Telnyx** for PSTN traffic and serving **Yealink** desk phones + **Peer Center Connect** mobile endpoints.

> **Important:** The mobile app does **not** store or ship Telnyx master API keys or Wazo admin credentials. Ordinary users authenticate to Peer Center HQ, which exchanges/issues scoped mobile session tokens and ephemeral/device-bound SIP credentials.

---

## 2. Mobile Authentication & Provisioning Flow

### Step 1: User Sign-In / Organization Invitation
- **Endpoint (Peer Center HQ):** `POST /api/v1/mobile/auth/login` or `POST /api/v1/mobile/auth/invite/accept`
- **Request:** `{ "email": "...", "password": "...", "device_id": "...", "platform": "ios|android", "app_version": "..." }` (or `{ "invite_token": "...", ... }`)
- **Response:**
  - `access_token` (short-lived JWT), `refresh_token`
  - `tenant`: `{ "id", "name", "slug", "locations": [...] }`
  - `user`: `{ "id", "name", "role": "member|admin", "extension", "did_number", "caller_id_name", "softphone_enabled": true }`
  - `wazo`: `{ "api_base_url", "auth_token", "auth_expires_at", "sip_domain", "sip_port": 5061, "sip_transport": "tls", "sip_username", "sip_password", "ice_servers": [...] }`

> **Zero-Config UX:** Users never type SIP servers, ports, or SIP passwords. Credentials are stored exclusively in **iOS Keychain** (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) and **Android Keystore / EncryptedSharedPreferences**.

### Step 2: Push Token Registration (APNs PushKit & FCM)
- **Wazo `wazo-auth`:** `POST /0.1/token` with `"mobile": true`
- **Device Token Registration:** `POST /api/v1/mobile/devices/push-token` (relayed to Wazo `wazo-auth` external mobile endpoint)
  - iOS: PushKit VoIP token (for incoming call wake) + standard APNs token (for missed calls/voicemail).
  - Android: FCM v1 registration token.
- **Wazo Server Prerequisite:** `wazo-auth` configured with `/0.1/external/mobile/config` (FCM service account JSON + APNs VoIP `.p12`/`.p8` key) and `wazo-webhookd` enabled for incoming call push triggers.

### Step 3: Device Revocation & Session Expiry
- Admin revokes device in Peer Center HQ -> Peer Center HQ:
  1. Revokes refresh/access tokens.
  2. Deletes/revokes `wazo-auth` mobile token and unregisters push token.
  3. Disables or rotates the device's Wazo SIP line password in `wazo-confd`.
- Mobile app receives `401 Unauthorized` or silent revocation push -> wipes Keychain/Keystore and returns to Sign-In screen.

---

## 3. Wazo & Peer Center HQ API Endpoints Used

| Capability | Service | Endpoint (Contract) |
| :--- | :--- | :--- |
| Directory / Staff List | `wazo-dird` / HQ | `GET /api/dird/0.1/directories/lookup/{profile}` & `GET /api/v1/mobile/directory` |
| Presence / Line Status | `wazo-calld` / `chatd` | `GET /api/calld/1.0/users/me/calls` & `GET /api/v1/mobile/presence` |
| Call History | `wazo-call-logd` | `GET /api/call-logd/1.0/users/me/cdr` |
| Voicemail List | `wazo-calld` | `GET /api/calld/1.0/users/me/voicemails` |
| Voicemail Audio | `wazo-calld` | `GET /api/calld/1.0/users/me/voicemails/messages/{msg_id}/recording` |
| Mark Voicemail Read | `wazo-calld` | `PUT /api/calld/1.0/users/me/voicemails/messages/{msg_id}` |
| Delete Voicemail | `wazo-calld` | `DELETE /api/calld/1.0/users/me/voicemails/messages/{msg_id}` |
| Business SMS/MMS (Future) | HQ -> Telnyx | `GET/POST /api/v1/mobile/messaging/conversations` (feature-flagged, off by default) |
| Admin Device Management | HQ Admin | `GET/DELETE /api/v1/admin/tenants/{id}/devices` |

---

## 4. Incoming-Call Push-to-Wake & Anti-Ghost-Ringing Contract
1. Caller dials DID (Telnyx -> Wazo).
2. Wazo rings desk phone (Yealink) and checks mobile endpoint registration (`wazo_sip_mobility` RFC 3840 `mobility` parameter).
3. `wazo-webhookd` sends high-priority push (`call_uuid`, `caller_name`, `caller_number`, `tenant_id`, `timestamp`) to APNs PushKit / FCM.
4. Mobile app wakes -> immediately presents CallKit (iOS) / Telecom `ConnectionService` (Android) -> sends SIP `REGISTER` over TLS with `mobility` contact param.
5. **Answered Elsewhere / Cancelled:** If the desk phone answers or the caller hangs up before mobile connects, Wazo sends a `call_cancel` / `call_answered_elsewhere` push (or SIP `CANCEL` with `Reason: SIP;cause=200;text="Call completed elsewhere"`), and the mobile app immediately dismisses CallKit / Telecom UI without logging a missed call.
