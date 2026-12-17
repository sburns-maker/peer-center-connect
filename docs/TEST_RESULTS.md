# Peer Center Connect — Test & Build Verification Results

**Date:** 2026-12-16  
**Environment:** macOS arm64 (`Darwin 27.0.0`), Flutter `3.50.1`, Dart `3.14.0`, OpenJDK `17.0.21.1`, Android SDK `36.0.0`, Android NDK `26.3.11579264` (Baresip build) / `28.2.13676358` (Gradle/CMake)

---

## 1. Verified Locally (Executed & Passed)

| Check | Command | Result |
| :--- | :--- | :--- |
| **Static Analysis** | `flutter analyze` | **0 issues** (`No issues found!`) |
| **Flutter Unit & Widget Tests** | `flutter test` | **16/16 tests passed** across 6 test files (`auth_and_tenant_isolation_test.dart`, `call_controller_and_sip_test.dart`, `sip_routing_and_method_channel_test.dart`, `v1_features_test.dart` incl. Transfer Directory search, `widget_smoke_test.dart`, `screenshots_test.dart`) |
| **HQ Bridge Python Tests** | `python3 -m unittest discover -s server/hq-bridge -p "test_*.py" -v` | **3/3 tests passed** (`test_login_push_token_and_admin_revocation`, `test_phone_only_role_and_cross_tenant_isolation`, `test_fcm_payload_shapes`) |
| **NDK Native Cross-Compile** | `./scripts/build_baresip_android.sh` | Compiled `openssl-3.3.2`, `opus-1.5.2`, `re-v4.14.0`, `baresip-v4.14.0` (`STATIC=ON`, 14 modules incl. `opensles`, `opus`, `g711`, `srtp`, `dtls_srtp`, `ice`, `stun`, `turn`, `in_band_dtmf`) for `arm64-v8a`, `armeabi-v7a`, and `x86_64` |
| **Optimized Release Split APKs** | `flutter build apk --release --split-per-abi` | `dist/peer-center-connect-arm64-v8a-release.apk` (**25M / 26.0 MB**, SHA-256: `1bfa0c3ac520826a0c2b2a9b28732b68991dd5424a11111e0e710e3bd014a40f`) & `dist/peer-center-connect-armeabi-v7a-release.apk` (**21M / 21.5 MB**, SHA-256: `4cf87baf50b7f6637582ed44edb8ef7b5811514f630e474dcd67506255bb0525`) — down **86–89%** from 191 MB fat debug APK |
| **Android App Bundle** | `flutter build appbundle --release` | `dist/peer-center-connect-release.aab` (**67M**, SHA-256: `f4c3f0b84f00e317966e29a7479430d8281127912dbc8b7f08b9258017fb6ea1`) |
| **Release Native Symbol Audit** | `llvm-nm -D --defined-only ... stripReleaseDebugSymbols/.../arm64-v8a/libpeercenter_sip.so` | Verified real `baresip_version`, `sys_libre_version_get`, `OpenSSL_version`, `opus_get_version_string`, `ua_register`, `call_hold`, `call_transfer`, and all 15 `BaresipEngine` JNI entrypoints |
| **Repository Secret Hygiene** | `git ls-files` audit | Verified zero `.jks`, `.keystore`, `.p12`, `.p8`, `.pem`, `.key`, `.env`, `key.properties`, or `google-services.json` tracked |

---

## 2. Test Scope Distinction (Mocked vs. Native vs. Unverified Live)
- **Mocked / Harnessed:** Flutter tests use `MockSipEngine`, `InMemoryCredentialStore`, `MockClient`, and `TestDefaultBinaryMessengerBinding`. Python tests validate `mock_hq_server.py`.
- **Real Compiled Native Code:** `libpeercenter_sip.so` links `baresip` v4.14.0, `libre` v4.14.0, `OpenSSL` 3.3.2, and `Opus` 1.5.2 via Android NDK and is packaged inside the release APKs and `.aab`.
- **NOT YET VERIFIED (Requires Disposable Credentials & Physical Devices):**
  - Live SIP TLS registration against staging Wazo (`port 5061`)
  - Real Telnyx PSTN inbound/outbound audio & SRTP media
  - Physical Android Telecom lock-screen call wake via real FCM (`google-services.json`) and `wazo-webhookd`
  - Simultaneous ring cancellation with a physical Yealink desk phone
  - Wi-Fi <-> Cellular mid-call handoff, proximity sensor hardware behavior, and physical Bluetooth headset audio
  - iOS Xcode/CocoaPods build and physical iPhone CallKit/PushKit validation (`Xcode.app` is not installed on this Mac)
