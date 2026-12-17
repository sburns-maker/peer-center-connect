# Peer Center Connect — Development Status

**Last Updated:** 2026-12-16  
**Repository:** `/Users/seanburns/.gemini/antigravity/scratch/peer-center-connect`  
**Target Platforms:** Android (API 24+ / Android 7.0+) & iOS (iOS 15.0+)  
**Framework:** Flutter `3.50.1` (Dart `3.14.0`) + Native Android JNI (`Baresip 4.14.0` + `libre 4.14.0` + `OpenSSL 3.3.2` + `Opus 1.5.2`) & Telecom / CallKit Bridges

---

## Current Phase
- [x] Phase 1–6: Baresip NDK SIP stack, JNI bridge, Telecom/Audio/Proximity/Voicemail/Contacts bridges, official Peer Center HQ branding, frozen Samsung-approved 1.0 UI
- [x] Phase 7: Searchable directory in Transfer dialog, hardened `baresip_jni.c` (`sip_verify_server yes`, quoted AOR creds, `mobility=mobile`, RFC 3261 `format_sip_uri`, live C version reporting), Wazo read-only & test-extension (`9901`/`9902`) scripts, `phone_only` + cross-tenant HQ bridge tests, R8-shrunk split release APKs (`25M`/`21M`) & `.aab` (`67M`), and iOS Podfile/entitlements/signing guide
- [ ] Phase 8: Live Wazo + Telnyx physical-device validation & private GitHub backup (blocked on credentials / remote authorization)

---

## Build & Verification Artifacts
- **ARM64 Release APK (Recommended for Samsung / modern Android):** `dist/peer-center-connect-arm64-v8a-release.apk` (`25M`, SHA-256: `1bfa0c3ac520826a0c2b2a9b28732b68991dd5424a11111e0e710e3bd014a40f`)
- **ARMv7 Release APK (Older 32-bit Android):** `dist/peer-center-connect-armeabi-v7a-release.apk` (`21M`, SHA-256: `4cf87baf50b7f6637582ed44edb8ef7b5811514f630e474dcd67506255bb0525`)
- **Play Store App Bundle:** `dist/peer-center-connect-release.aab` (`67M`, SHA-256: `f4c3f0b84f00e317966e29a7479430d8281127912dbc8b7f08b9258017fb6ea1`)
- **Baresip Audit:** `docs/BARESIP_NATIVE_AUDIT.md`
- **Feature Matrix:** `docs/FEATURE_MATRIX.md`
- **Live Call Readiness Guide:** `docs/FIRST_LIVE_CALL_CHECKLIST.md`
- **iOS Build & Signing Guide:** `docs/IOS_BUILD_AND_SIGNING_GUIDE.md`
- **Test Summary:** `docs/TEST_RESULTS.md`

---

## Remaining Blockers Requiring User Credentials / Access
1. **Private GitHub Backup:** Neither `gh` CLI nor an authorized `origin` git remote is configured on this machine. Run:
   ```bash
   gh auth login   # or configure SSH key / PAT
   gh repo create peer-center-connect --private --source=. --remote=origin --push
   ```
2. **Firebase FCM (`google-services.json`):** Drop `android/app/google-services.json` into `android/app/` and upload the Firebase Admin service account JSON to staging Wazo via `server/wazo/configure_mobile_push.sh.template`.
3. **Live Wazo + Telnyx Staging Credentials:** Needed to execute `docs/FIRST_LIVE_CALL_CHECKLIST.md` (extensions `9901`/`9902` + temporary Telnyx DID) and verify real SIP TLS calls and audio.
4. **iOS Local Compilation:** Full `Xcode.app` + CocoaPods are not installed on this Mac (CI checks unsigned builds via `.github/workflows/ios.yml`).
