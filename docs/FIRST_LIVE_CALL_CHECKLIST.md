# First Live Wazo + Telnyx Call — Readiness & Credential Checklist

Do **not** use United Way production DIDs or modify production Peer Center HQ, Wazo, or Telnyx routing during initial live-call testing. Use an isolated staging tenant and temporary test DIDs.

---

## 1. Verify Deployed Wazo Version & Capabilities First
Before connecting a physical device, check the staging Wazo host:
```bash
wazo-version || dpkg -l | grep wazo
asterisk -rx "pjsip show transports"
asterisk -rx "pjsip show endpoints"
```
Confirm:
1. `transport-tls` on port `5061` has a publicly trusted TLS certificate (exported automatically from Android's `AndroidCAStore` by `BaresipEngine`).
2. Mobile PJSIP endpoint template uses `media_encryption=sdes`, `rtp_symmetric=yes`, `force_rport=yes`, `rewrite_contact=yes`, `allow=!all,opus,ulaw,alaw`, and `wazo_sip_mobility`.

---

## 2. Required Test Credentials & Infrastructure Inputs

| Item | Where Configured | Example / Format |
| :--- | :--- | :--- |
| **Staging Peer Center HQ URL** | App Sign-In screen (`Staging / Test Server URL`) or `AuthService.hqBaseUrl` | `https://staging.peercenterhq.example` (or local `server/hq-bridge/mock_hq_server.py`) |
| **Test Staff Email & Password** (or Invite Code) | Peer Center HQ staging tenant | Disposable test user (`softphone_enabled: true`, `role: phone_only` or `member`) |
| **Isolated Wazo Tenant UUID** | Staging Wazo (`wazo-auth` / `wazo-confd`) | Separate sandbox tenant (e.g. `uwsa-test`) |
| **Wazo API Base URL** | Returned by HQ -> `wazo.api_base_url` | `https://staging-wazo.peercenterhq.example` |
| **Wazo SIP TLS Domain & Port** | Returned by HQ -> `wazo.sip_domain`, `wazo.sip_port` | `staging-sip.peercenterhq.example`, port `5061`, transport `tls` |
| **Mobile SIP Line Credentials** | Provisioned per device in `wazo-confd` | Device-scoped PJSIP line |
| **Temporary Telnyx Test DID** | Telnyx portal -> Wazo staging trunk | 1–2 temporary test DIDs routed to `uwsa-test` |
| **Firebase `google-services.json`** | Drop into `android/app/google-services.json` (git-ignored) + enable Google Services plugin | From Firebase Console project for `com.peercenter.connect` |
| **Wazo FCM Service Account JSON** | Uploaded via `server/wazo/configure_mobile_push.sh.template` | Firebase Admin SDK service account JSON |

---

## 3. Physical Samsung / Android Validation Checklist
Install `dist/peer-center-connect-debug.apk` (`adb install -r dist/peer-center-connect-debug.apk`):
1. **Branding & UI:** Confirm official Peer Center HQ app icon, splash logo, `Peer Center Connect` name, 2-column Home favorites, compact Calls/Contacts rows, and Light/Dark/System theme persistence.
2. **Registration:** Sign in -> verify `Live Service Connected` banner (`Wazo SIP TLS + SRTP`) and `Settings -> SIP Engine` shows `baresip 4.14.0 / libre 4.14.0 / OpenSSL 3.3.2 / Opus 1.5.2`.
3. **Outbound PSTN & Multi-Line Caller ID:** Select an authorized line on Keypad -> dial a test number -> verify two-way audio, live `MM:SS` timer, and authorized temporary Telnyx DID displayed as Caller ID.
4. **Samsung 3×2 Active Call Controls:**
   - **Speaker** toggles Speakerphone <-> Earpiece.
   - **Bluetooth** detects connected earbuds/headset and allows device selection.
   - **Proximity Sensor** turns off screen near ear during Earpiece calls and restores screen on Speaker/Bluetooth/Hold.
   - **Minimize** (`v` button or Android Back) collapses to the persistent teal `"Tap to return to call"` bar while audio stays live.
5. **Inbound Background & Lock-Screen Call:** Lock phone screen / reclaim app process -> call temporary Telnyx DID -> verify FCM wakes `PeerCenterFirebaseService` -> Android Telecom incoming call UI appears -> answer and verify audio.
6. **Anti-Ghost-Ringing:** Ring both a Yealink desk phone and Samsung phone -> answer on Yealink -> verify Samsung stops ringing immediately without a false missed call.
7. **Network Handoff:** Toggle Wi-Fi off mid-call (LTE/5G handoff) and verify automatic SIP recovery.
8. **Voicemail Audio:** Play a real Wazo voicemail recording and test `*98` greeting access.
