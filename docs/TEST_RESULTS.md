# Peer Center Connect — Test & Build Verification Results

**Date:** 2026-12-16  
**Environment:** macOS arm64 (`Darwin 27.0.0`), Flutter `3.50.1`, Dart `3.14.0`, OpenJDK `17.0.21.1`, Android SDK `36.0.0`, Android NDK `26.3.11579264` (Baresip build) / `28.2.13676358` (Gradle/CMake)

---

## 1. Verified Locally (Executed & Passed)

| Check | Command | Result |
| :--- | :--- | :--- |
| **Static Analysis** | `flutter analyze` | **0 issues** (`No issues found!`) |
| **Flutter Unit & Widget Tests** | `flutter test` | **16/16 tests passed** across 6 test files (`auth_and_tenant_isolation_test.dart`, `call_controller_and_sip_test.dart`, `sip_routing_and_method_channel_test.dart`, `v1_features_test.dart`, `widget_smoke_test.dart`, `screenshots_test.dart`) |
| **HQ Bridge Python Tests** | `python3 -m unittest discover -s server/hq-bridge -p "test_*.py" -v` | **2/2 tests passed** (`test_login_push_token_and_admin_revocation`, `test_fcm_payload_shapes`) |
| **NDK Native Cross-Compile** | `./scripts/build_baresip_android.sh` | Compiled `openssl-3.3.2`, `opus-1.5.2`, `re-v4.14.0`, `baresip-v4.14.0` (`STATIC=ON`, 14 modules incl. `opensles`, `opus`, `g711`, `srtp`, `dtls_srtp`, `ice`, `stun`, `turn`, `in_band_dtmf`) for `arm64-v8a`, `armeabi-v7a`, and `x86_64` |
| **Android Test APK Build** | `flutter build apk --debug` | Built `dist/peer-center-connect-debug.apk` (**191 MB**, SHA-256: `f20cefe2080fe7ef46fec0de4efc1dd99c740b82f3a01884a04dca059b55539f`) |
| **APK Branding & Native Audit** | `unzip -l dist/peer-center-connect-debug.apk` & `llvm-nm` | Confirmed `lib/arm64-v8a/libpeercenter_sip.so`, `lib/armeabi-v7a/libpeercenter_sip.so`, `lib/x86_64/libpeercenter_sip.so`, and official Peer Center launcher/splash PNGs (`ic_launcher_foreground.png`, `launch_logo.png`, `mipmap-*/ic_launcher.png`) packaged in APK |
| **UI Screenshot Capture** | `flutter test --dart-define=CAPTURE_SCREENSHOTS=true --update-goldens test/screenshots_test.dart` | Captured 8 PNGs (`01_sign_in.png` .. `08_home_dark.png`) in `docs/screenshots/` with zero layout overflows |

---

## 2. Test Scope Distinction (Mocked vs. Native vs. Unverified Live)
- **Mocked / Harnessed:** Flutter tests use `MockSipEngine`, `InMemoryCredentialStore`, `MockClient`, and `TestDefaultBinaryMessengerBinding`. Python tests validate `mock_hq_server.py`.
- **Real Compiled Native Code:** `libpeercenter_sip.so` links `baresip` v4.14.0, `libre` v4.14.0, `OpenSSL` 3.3.2, and `Opus` 1.5.2 via Android NDK and is packaged inside `dist/peer-center-connect-debug.apk`, alongside Kotlin `AudioRouteManager`, `ProximitySensorController`, `VoicemailAudioPlayer`, `LocalContactsBridge`, `PeerCenterConnectionService`, and `PeerCenterFirebaseService`.
- **NOT YET VERIFIED (Requires Disposable Credentials & Physical Devices):**
  - Live SIP TLS registration against staging Wazo (`port 5061`)
  - Real Telnyx PSTN inbound/outbound audio & SRTP media
  - Physical Android Telecom lock-screen call wake via real FCM (`google-services.json`) and `wazo-webhookd`
  - Simultaneous ring cancellation with a physical Yealink desk phone
  - Wi-Fi <-> Cellular mid-call handoff, proximity sensor hardware behavior, and physical Bluetooth headset audio
  - iOS Xcode/CocoaPods build and physical iPhone CallKit/PushKit validation (`Xcode.app` is not installed on this Mac)
