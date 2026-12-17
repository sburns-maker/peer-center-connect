# Peer Center Connect — Development Status

**Last Updated:** 2026-12-16  
**Repository:** `/Users/seanburns/.gemini/antigravity/scratch/peer-center-connect`  
**Target Platforms:** Android (API 24+ / Android 7.0+) & iOS (iOS 15.0+)  
**Framework:** Flutter `3.50.1` (Dart `3.14.0`) + Native Android JNI (`Baresip 4.14.0` + `libre 4.14.0` + `OpenSSL 3.3.2` + `Opus 1.5.2`) & Telecom / CallKit Bridges

---

## Current Phase
- [x] Phase 1–6: Baresip NDK SIP stack, JNI bridge, Telecom/Audio/Proximity/Voicemail/Contacts bridges, official Peer Center HQ branding, frozen Samsung-approved 1.0 UI
- [x] Phase 7: Searchable directory in Transfer dialog, hardened `baresip_jni.c` (`sip_verify_server yes`, quoted AOR creds, `mobility=mobile`, RFC 3261 `format_sip_uri`, live C version reporting), Wazo read-only & test-extension (`9901`/`9902`) scripts, `phone_only` + cross-tenant HQ bridge tests, R8-shrunk split release APKs & `.aab`, and iOS Podfile/entitlements/signing guide
- [x] Phase 8A: Firebase `peer-center-connect` (`com.peercenter.connect`) wired into Android build via `google-services.json` (Analytics/Auth/Firestore deactivated), `FcmTokenManager.kt`, `PushTokenService`, opaque `PeerCenterFirebaseService`, server-side FCM HTTP v1 relay (`server/wazo/fcm_v1_relay.py`), and rebuilt ARM64 APK
- [ ] Phase 8B: Live Wazo + Telnyx + FCM physical-device validation & private GitHub backup (blocked on server-side service account / staging Wazo credentials / GitHub remote auth)

---

## Build & Verification Artifacts
- **ARM64 Release APK (with Firebase `peer-center-connect` FCM):** `dist/peer-center-connect-arm64-v8a-release.apk` (`25M / 26.1 MB`, SHA-256: `b9a8ac4a4360c711f7a6c6fe408d9d2f0c413a897a526fc18117d27d5c7668a5`)
- **Baresip Audit:** `docs/BARESIP_NATIVE_AUDIT.md`
- **FCM HTTP v1 Server Setup Guide:** `docs/FCM_WAZO_SERVER_SETUP.md`
- **Feature Matrix:** `docs/FEATURE_MATRIX.md`
- **Live Call Readiness Guide:** `docs/FIRST_LIVE_CALL_CHECKLIST.md`
- **iOS Build & Signing Guide:** `docs/IOS_BUILD_AND_SIGNING_GUIDE.md`
- **Test Summary:** `docs/TEST_RESULTS.md`

---

## Remaining Blockers Requiring User Credentials / Access
1. **Server-Side FCM HTTP v1 Credentials:** Generate a restricted FCM Messaging service account JSON for `peer-center-connect`, store it outside git (`/etc/peercenter/secrets/fcm-v1-sa.json`), and configure staging Wazo `wazo-webhookd` per `docs/FCM_WAZO_SERVER_SETUP.md`.
2. **Private GitHub Backup:** Neither `gh` CLI nor an authorized `origin` git remote is configured on this machine. Run:
   ```bash
   gh auth login   # or configure SSH key / PAT
   gh repo create peer-center-connect --private --source=. --remote=origin --push
   ```
3. **Live Wazo + Telnyx Staging Credentials:** Needed to execute `docs/FIRST_LIVE_CALL_CHECKLIST.md` (extensions `9901`/`9902` + temporary Telnyx DID) and verify real SIP TLS calls and audio.
4. **iOS Local Compilation:** Full `Xcode.app` + CocoaPods are not installed on this Mac (CI checks unsigned builds via `.github/workflows/ios.yml`).
