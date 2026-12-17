# First Live Wazo + Telnyx Call — Readiness & Credential Checklist

Do **not** use United Way production DIDs or modify production Peer Center HQ, Wazo, or Telnyx routing during initial live-call testing. Use an isolated staging tenant and temporary test DIDs.

---

## 1. Required Test Credentials & Infrastructure Inputs

| Item | Where Configured | Example / Format |
| :--- | :--- | :--- |
| **Staging Peer Center HQ URL** | App Sign-In screen (`Staging / Test Server URL`) or `AuthService.hqBaseUrl` | `https://staging.peercenterhq.example` (or local `server/hq-bridge/mock_hq_server.py`) |
| **Test Staff Email & Password** (or Invite Code) | Peer Center HQ staging tenant | Disposable test user with `softphone_enabled: true` |
| **Isolated Wazo Tenant UUID** | Staging Wazo (`wazo-auth` / `wazo-confd`) | Separate sandbox tenant (e.g. `uwsa-test`) |
| **Wazo API Base URL** | Returned by HQ `/api/v1/mobile/auth/login` -> `wazo.api_base_url` | `https://staging-wazo.peercenterhq.example` |
| **Wazo SIP TLS Domain & Port** | Returned by HQ -> `wazo.sip_domain`, `wazo.sip_port` | `staging-sip.peercenterhq.example`, port `5061`, transport `tls` |
| **Mobile SIP Line Credentials** | Provisioned per device in `wazo-confd` -> `wazo.sip_username`, `wazo.sip_password` | Device-scoped PJSIP line with `transport-tls`, `media_encryption=sdes`, `opus,ulaw,alaw` |
| **Temporary Telnyx Test DID** | Telnyx portal -> Wazo staging trunk | 1–2 temporary test DIDs routed to `uwsa-test` |
| **Firebase `google-services.json`** | Drop into `android/app/google-services.json` (git-ignored) + apply Google Services plugin | From Firebase Console project for `com.peercenter.connect` |
| **Wazo FCM Service Account JSON** | Uploaded to Wazo via `server/wazo/configure_mobile_push.sh.template` | Firebase Admin SDK service account JSON |

---

## 2. Server-Side Prerequisites Before Physical-Device Testing
1. Verify Wazo Asterisk PJSIP has a `transport-tls` listener on port `5061` with a valid publicly trusted TLS certificate (e.g., Let's Encrypt; Android's `AndroidCAStore` CAs are exported automatically by `BaresipEngine`).
2. Verify `wazo-confd` mobile SIP line template enables `media_encryption=sdes`, `rtp_symmetric=yes`, `force_rport=yes`, `rewrite_contact=yes`, and `wazo_sip_mobility`.
3. Run `server/wazo/configure_mobile_push.sh.template` against the staging Wazo instance to register the FCM service account JSON and verify `wazo-webhookd` mobile push subscriptions.
4. Implement/deploy the endpoints documented in `server/hq-bridge/openapi.yaml` on staging Peer Center HQ.

---

## 3. Physical-Device Validation Gate (Required Before Any Live Claim)
Install `dist/peer-center-connect-debug.apk` on two physical Android devices (`adb install -r dist/peer-center-connect-debug.apk`), including one older Android 8–10 device:
1. **Registration:** Sign in -> verify `Connected · Ready for Business Calls` banner (Wazo `wazo-confd` / `pjsip show endpoints` confirms `Avail` over TLS).
2. **Outbound PSTN Call:** Dial a mobile/landline number -> verify two-way Opus/G.711 audio, SRTP encryption on Wazo, and authorized temporary Telnyx business DID displayed as Caller ID.
3. **Inbound Background & Lock-Screen Call:** Lock phone screen / background app -> call temporary Telnyx DID -> verify FCM wakes `PeerCenterFirebaseService` -> Telecom incoming-call screen appears -> answer and verify audio.
4. **Anti-Ghost-Ringing (Simultaneous Ring):** Ring both a test Yealink desk phone and Android softphone -> answer on Yealink -> verify Android stops ringing immediately and does not log a false missed call.
5. **In-Call Controls & Transfers:** Verify Mute/Unmute, Earpiece/Speaker/Bluetooth routing, Hold/Resume, DTMF IVR tones, Blind Transfer, and Attended Transfer.
6. **Network Handoff:** Toggle Wi-Fi off mid-call (handoff to LTE/5G) and confirm `BaresipEngine` re-registers and audio recovers.
