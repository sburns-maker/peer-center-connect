# Peer Center Connect — Test & Build Verification Results

**Date:** 2026-12-16  
**Environment:** macOS arm64 (`Darwin 27.0.0`), Flutter `3.50.1`, Dart `3.14.0`, OpenJDK `17.0.21.1`, Android SDK `36.0.0`, Android NDK `26.3.11579264` (Baresip build) / `28.2.13676358` (Gradle/CMake)

---

## 1. Verified Locally (Executed & Passed)

| Check | Command | Result |
| :--- | :--- | :--- |
| **Static Analysis** | `flutter analyze` | **0 issues** (`No issues found!`) |
| **Flutter Unit & Widget Tests** | `flutter test` | **20/20 tests passed** across 7 test files (`auth_and_tenant_isolation_test.dart`, `call_controller_and_sip_test.dart`, `fcm_push_token_test.dart`, `sip_routing_and_method_channel_test.dart`, `v1_features_test.dart`, `widget_smoke_test.dart`, `screenshots_test.dart`) |
| **HQ Bridge Python Tests** | `python3 -m unittest discover -s server/hq-bridge -p "test_*.py" -v` | **4/4 tests passed** (`test_fcm_payload_shapes`, `test_login_push_token_and_admin_revocation`, `test_phone_only_role_and_cross_tenant_isolation`, `test_push_token_refresh_and_delete`) |
| **Wazo FCM HTTP v1 Relay Tests** | `python3 -m unittest discover -s server/wazo -p "test_*.py" -v` | **3/3 tests passed** (`test_opaque_fcm_payloads_contain_zero_pii`, `test_wazo_webhook_translation_strips_caller_pii_and_verifies_hmac`, `test_rs256_jwt_signing_oauth_caching_and_unregistered_pruning`) |
| **NDK Native Cross-Compile** | `./scripts/build_baresip_android.sh` | Compiled `openssl-3.3.2`, `opus-1.5.2`, `re-v4.14.0`, `baresip-v4.14.0` (`STATIC=ON`, 14 modules incl. `opensles`, `opus`, `g711`, `srtp`, `dtls_srtp`, `ice`, `stun`, `turn`, `in_band_dtmf`) for `arm64-v8a`, `armeabi-v7a`, and `x86_64` |
| **Optimized ARM64 Release APK (with `google-services.json`)** | `flutter build apk --release --target-platform android-arm64 --split-per-abi` | `dist/peer-center-connect-arm64-v8a-release.apk` (**25M / 26.1 MB**, SHA-256: `b9a8ac4a4360c711f7a6c6fe408d9d2f0c413a897a526fc18117d27d5c7668a5`); `processReleaseGoogleServices` generated `project_id=peer-center-connect`; zero Analytics/Firestore/Auth dependencies |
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
