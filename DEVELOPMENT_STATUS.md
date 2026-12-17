# Peer Center Connect — Development Status

**Last Updated:** 2026-12-16  
**Repository:** `/Users/seanburns/.gemini/antigravity/scratch/peer-center-connect`  
**Target Platforms:** Android (API 24+ / Android 7.0+) & iOS (iOS 15.0+)  
**Framework:** Flutter `3.50.1` (Dart `3.14.0`) + Native Android JNI (`Baresip 4.14.0` + `libre 4.14.0` + `OpenSSL 3.3.2` + `Opus 1.5.2`) & Telecom / CallKit Bridges

---

## Current Phase
- [x] Phase 1: Infrastructure inspection & SIP engine licensing evaluation (`Baresip BSD-3-Clause`)
- [x] Phase 2: Native application architecture, security, licensing & integration contract design
- [x] Phase 3: Flutter, Dart, OpenJDK 17, CMake/Ninja & Android SDK/NDK setup + platform scaffolding
- [x] Phase 4: Cross-compile Baresip, libre, OpenSSL & Opus via Android NDK (`arm64-v8a`, `armeabi-v7a`, `x86_64`)
- [x] Phase 5: JNI wrapper (`baresip_jni.c`), Android Telecom (`PeerCenterConnectionService.kt`), `AudioRouteManager.kt`, `ProximitySensorController.kt`, `VoicemailAudioPlayer.kt`, `LocalContactsBridge.kt`, FCM wake/cancel (`PeerCenterFirebaseService.kt`), and `SessionRoutingSipEngine`
- [x] Phase 6: Official Peer Center HQ logo branding, Samsung-style 3×2 active call grid, minimizable call bar, 2-column Home favorites, presence (`Available`/`Away`/`DND`), multi-line authorized caller ID, searchable compact lists, and persisted Light/Dark/System theme
- [x] Phase 7: Server-side Wazo push config template, OpenAPI spec, Python HQ bridge harness, CI workflows (`.github/workflows/android.yml`, `ios.yml`), expanded tests (`16/16` Flutter + `2/2` Python), and installable APK (`dist/peer-center-connect-debug.apk`)
- [ ] Phase 8: Physical-device live Wazo + Telnyx validation (see `docs/FIRST_LIVE_CALL_CHECKLIST.md`)

---

## Build & Verification Artifacts
- **Installable Android Test APK:** `dist/peer-center-connect-debug.apk`
  - Size: `191 MB`
  - SHA-256: `f20cefe2080fe7ef46fec0de4efc1dd99c740b82f3a01884a04dca059b55539f`
  - Packaged Native Libraries: `lib/arm64-v8a/libpeercenter_sip.so`, `lib/armeabi-v7a/libpeercenter_sip.so`, `lib/x86_64/libpeercenter_sip.so`
- **Feature Matrix:** `docs/FEATURE_MATRIX.md`
- **Live Call Readiness Guide:** `docs/FIRST_LIVE_CALL_CHECKLIST.md`
- **Test Summary:** `docs/TEST_RESULTS.md`
- **Licensing Audit:** `docs/THIRD_PARTY_LICENSES.md`
- **Screenshots:** `docs/screenshots/01_sign_in.png` .. `08_home_dark.png`

---

## Known Gaps / Remaining Validation
1. **Live SIP Signaling & Physical-Device Audio:** Real SIP TLS registration, Telnyx PSTN audio/SRTP, Bluetooth headset hardware selection, and proximity sensor lock-screen behavior have **not** been tested against a live Wazo server yet; see `docs/FIRST_LIVE_CALL_CHECKLIST.md`.
2. **Firebase Config (`google-services.json`):** Drop `android/app/google-services.json` into `android/app/` (and apply `com.google.gms.google-services`) when connecting a Firebase project for live FCM pushes.
3. **iOS Native Baresip XCFramework & Xcode Build:** Full `Xcode.app` and CocoaPods are not installed on this Mac; iOS CallKit/PushKit scaffolding (`ios/Runner/AppDelegate.swift`) is preserved and checked by `.github/workflows/ios.yml`.
