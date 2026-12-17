# First Live Wazo + Telnyx Call — Readiness & Credential Checklist

Do **not** use United Way production DIDs or modify production Peer Center HQ, Wazo, or Telnyx routing during initial live-call testing. Use an isolated staging tenant and temporary test DIDs.

---

## 1. Verify Deployed Wazo Version & Capabilities First (Read-Only)
Run [server/wazo/verify_wazo_readiness.sh](../server/wazo/verify_wazo_readiness.sh) on your staging Wazo host:
- Confirms `wazo-version`, `wazo-auth`, `wazo-confd`, `wazo-calld`, `wazo-dird`, `wazo-call-logd`, `wazo-webhookd`, and `asterisk` health.
- Confirms `transport-tls` on port `5061` with a valid publicly trusted TLS certificate (`sip_verify_server yes` is enforced in `baresip_jni.c`).
- Confirms Telnyx SIP trunk registration and `wazo_sip_mobility`.

---

## 2. Provision Dedicated Test Extensions (`9901` & `9902`) Without Disrupting Production
1. Configure Firebase project for `com.peercenter.connect`, download `google-services.json` to `android/app/google-services.json` (git-ignored; automatically picked up by `android/app/build.gradle.kts`), and rebuild the APK (`flutter build apk --release --split-per-abi`).
2. Run `server/wazo/configure_mobile_push.sh.template` against your **isolated staging Wazo tenant** to upload the Firebase Admin SDK service account JSON and create the `pcc_mobile_tls_srtp` template (`media_encryption=sdes`, `opus,ulaw,alaw`, `max_contacts=3`).
3. Run `server/wazo/test_extension_setup.sh.template` to provision isolated test extensions `9901` and `9902` (never touching production extensions or United Way numbers).
4. Route 1–2 temporary Telnyx test DIDs to the staging tenant's test context.

---

## 3. Required Inputs on the Samsung Test Phone
Install `dist/peer-center-connect-arm64-v8a-release.apk` (`adb install -r dist/peer-center-connect-arm64-v8a-release.apk`), open **Staging / Test Server URL** on the Sign-In screen, enter your staging Peer Center HQ URL, and sign in with a test account (`phone_only` or `member`).

---

## 4. Physical Samsung / Android Live-Call Validation Gate
1. **SIP TLS Registration:** Confirm `Live Service Connected` banner and `Settings -> SIP Engine` displays live versions from `baresip_version()` / `OpenSSL_version()` / `opus_get_version_string()`.
2. **Internal Extension Call (`9901` -> `9902`):** Verify two-way Opus/G.711 audio, SRTP encryption, `MM:SS` timer, and contact name display.
3. **External Telnyx PSTN Call:** Dial an external mobile phone -> verify temporary Telnyx DID appears as Caller ID (never personal cell number).
4. **Samsung 3×2 Controls:** Test **Mute**, **Keypad** (DTMF tones on IVR), **Speaker** (Speaker <-> Earpiece), **Bluetooth** device picker, **Hold/Resume**, **Transfer** (searchable org directory + Blind & Attended transfer), **Minimize** bar, **Swap**, and **Proximity Sensor**.
5. **Background & Lock-Screen Incoming Call:** Lock screen / kill app -> call temporary Telnyx DID -> verify FCM wakes `PeerCenterFirebaseService` -> Telecom UI answers cleanly.
6. **Simultaneous Ring & Anti-Ghost-Ringing:** Ring Yealink desk phone + Samsung together -> answer on Yealink -> verify Samsung cancels ringing without a false missed call.
7. **Network Handoff & Voicemail:** Switch Wi-Fi off mid-call (LTE/5G recovery) and test Wazo voicemail playback + `*98` greeting.
