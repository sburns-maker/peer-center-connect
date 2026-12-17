# Backend Integration Contract — Peer Center HQ, Wazo & Telnyx

## 1. Infrastructure Topology
- **Peer Center HQ (`peercenterhq.com`)**: Multi-tenant organizational management, user authentication, tenant isolation, device enrollment/revocation, and administrative console.
- **Telnyx**: SIP trunking carrier providing DIDs/telephone numbers, PSTN termination/origination, outbound business Caller ID, E911 (when provisioned per DID/location), and future SMS/MMS.
- **Self-Hosted Wazo Platform**: Multi-tenant PBX/telephony engine (Asterisk `res_pjsip`, `wazo-auth`, `wazo-confd`, `wazo-calld`, `wazo-dird`, `wazo-call-logd`, `wazo-chatd`, `wazo-webhookd`) trunked to **Telnyx** for PSTN traffic and serving **Yealink** desk phones + **Peer Center Connect** mobile endpoints.

> **Important:** The mobile app does **not** store or ship Telnyx master API keys or Wazo admin credentials. Ordinary users authenticate to Peer Center HQ, which exchanges/issues scoped mobile session tokens and device-bound SIP credentials.

---

## 2. Mobile Authentication & Provisioning Flow

### Step 1: User Sign-In / Organization Invitation
- **Endpoint (Peer Center HQ):** `POST /api/v1/mobile/auth/login` or `POST /api/v1/mobile/auth/invite/accept`
- **Request:** `{ "email": "...", "password": "...", "device_id": "...", "platform": "ios|android", "app_version": "..." }`
- **Response:**
  - `access_token` (short-lived JWT), `refresh_token`
  - `tenant`: `{ "id", "name", "slug", "messaging_enabled": false, "locations": [...] }`
  - `user`:
    - `role`: `"phone_only"` | `"member"` | `"admin"` (`phone_only` grants zero access to Peer Center HQ clinical/client records)
    - `extension`, `business_number`, `caller_id_name`, `softphone_enabled`
    - `authorized_lines`: `[{ "id", "label", "number", "caller_id_name", "office_location_id" }]`
  - `wazo`: `{ "api_base_url", "wazo_auth_token", "sip_domain", "sip_port": 5061, "sip_transport": "tls", "sip_username", "sip_password", "stun_servers": [...] }`

### Step 2: Push Token Registration (FCM HTTP v1 & APNs PushKit)
- **Android Firebase Project:** `peer-center-connect` (free Spark plan, FCM Cloud Messaging API v1 only; Analytics, Auth, and Firestore remain disabled).
- **Device Token Registration:** `POST /api/v1/mobile/devices/push-token` (relayed to Peer Center HQ push registry and Wazo `wazo-auth` `/0.1/users/me/external/mobile`). Token rotation triggers `onNewToken` -> automatic re-upload; sign-out calls `DELETE /api/v1/mobile/devices/push-token` and deletes the local FCM token.
- **Server-Side FCM HTTP v1 Relay:** `server/wazo/fcm_v1_relay.py` authenticates via Service Account OAuth2 JWT (`https://www.googleapis.com/auth/firebase.messaging`) and sends **strictly opaque, data-only** payloads (`event`, `event_id`, `call_id`, `tenant_ref`, `ts`) — zero caller/participant names, phone numbers, or org names cross FCM.
- **Wazo Server Prerequisite:** `wazo-webhookd` HTTP subscription (Mode A, recommended) or `wazo-auth` `/0.1/external/mobile/config` (Mode B); see `docs/FCM_WAZO_SERVER_SETUP.md`.

### Step 3: Device Revocation & Session Expiry
- Admin revokes device in Peer Center HQ -> revokes tokens, deletes `wazo-auth` mobile token, and rotates Wazo SIP line password in `wazo-confd`.

---

## 3. Wazo & Peer Center HQ API Endpoints Used

| Capability | Service | Endpoint (Contract) |
| :--- | :--- | :--- |
| Directory / Staff List | `wazo-dird` / HQ | `GET /api/dird/0.1/directories/lookup/{profile}` |
| Presence Sync | `wazo-chatd` | `PUT /api/chatd/1.0/users/me/presences` (`available`, `away`, `dnd`) |
| Call Forwarding | `wazo-confd` | `PUT /api/confd/1.1/users/me/forwards/unconditional` |
| Call History | `wazo-call-logd` | `GET /api/call-logd/1.0/users/me/cdr` |
| Voicemail List | `wazo-calld` | `GET /api/calld/1.0/users/me/voicemails` |
| Voicemail Audio | `wazo-calld` | `GET /api/calld/1.0/users/me/voicemails/messages/{msg_id}/recording` (requires `X-Auth-Token` + `Wazo-Tenant`) |
| Mark / Delete Voicemail | `wazo-calld` | `PUT` / `DELETE /api/calld/1.0/users/me/voicemails/messages/{msg_id}` |
| Business SMS/MMS (Future) | HQ -> Telnyx | `GET/POST /api/v1/mobile/messaging/conversations` (disabled until 10DLC & org authorization) |
| Admin Device Management | HQ Admin | `GET/DELETE /api/v1/admin/tenants/{id}/devices` |
| Unregister Push Token | HQ + `wazo-auth` | `DELETE /api/v1/mobile/devices/push-token` / `DELETE /api/auth/0.1/users/me/external/mobile` |

---

## 4. Incoming-Call Push-to-Wake & Anti-Ghost-Ringing Contract
1. Caller dials DID (Telnyx -> Wazo).
2. Wazo rings desk phone (Yealink) and checks mobile endpoint registration (`wazo_sip_mobility`).
3. `wazo-webhookd` triggers the Peer Center HQ FCM HTTP v1 relay (`server/wazo/fcm_v1_relay.py`), sending a strictly **opaque** high-priority data message (`event`, `event_id`, `call_id`, `tenant_ref`, `ts`) with zero caller PII.
4. Mobile app wakes -> presents CallKit (iOS) / Telecom `ConnectionService` (Android) with generic privacy-safe display text -> sends SIP `REGISTER` over TLS -> receives verified Caller ID inside the authenticated SIP `INVITE`.
5. **Answered Elsewhere / Cancelled:** Wazo sends `call_answered_elsewhere` / `call_cancel` push (or SIP `CANCEL` with `Reason: SIP;cause=200;text="Call completed elsewhere"`), and mobile dismisses ringing immediately without logging a missed call.
