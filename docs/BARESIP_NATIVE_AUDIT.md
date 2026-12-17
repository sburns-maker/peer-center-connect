# Native Baresip SIP Engine Audit

**Target Library:** `libpeercenter_sip.so` (`android/app/src/main/cpp/baresip_jni.c`)  
**Linked Static Archives (`arm64-v8a`, `armeabi-v7a`, `x86_64`):**
- `libbaresip.a` (`baresip v4.14.0`, BSD-3-Clause)
- `libre.a` (`re v4.14.0`, BSD-3-Clause)
- `libopus.a` (`opus 1.5.2`, BSD-3-Clause)
- `libssl.a` & `libcrypto.a` (`OpenSSL 3.3.2`, Apache-2.0)

---

## 1. Verification That Native Code Uses Real SIP (Not Simulated)
1. **Live Event Loop & State Machine:** `baresip_loop_thread` calls `libre_init()`, `conf_configure_buf()`, `baresip_init()`, `ua_init("PeerCenterConnect/1.0", true, true, true)`, `conf_modules()`, `bevent_register()`, and `re_main(NULL)` — running the genuine Baresip/libre SIP stack on its own `pthread`.
2. **Real Native Audio & Codecs:** Loads static modules compiled into `libbaresip.a`: `opensles`, `opus`, `g711`, `auconv`, `auresamp`, `srtp`, `dtls_srtp`, `ice`, `stun`, `turn`, `in_band_dtmf`, `account`, `contact`, `uuid`.
3. **Real SIP Operations:** Every JNI call routes to Baresip C APIs (`ua_alloc`, `ua_register`, `ua_connect`, `ua_answer`, `ua_hangup`, `audio_mute`, `call_hold`, `call_send_digit`, `call_transfer`, `call_replace_transfer`, `uag_reset_transp`) bracketed by `re_thread_enter()` / `re_thread_leave()`.
4. **Live vs. Demo Isolation in Dart:** `SessionRoutingSipEngine` (`lib/core/sip/sip_engine_bridge.dart`) routes all live Peer Center HQ sessions to `MethodChannelSipEngine` -> `MainActivity.kt` -> `BaresipEngine.kt` -> `libpeercenter_sip.so`. `MockSipEngine` is used **only** in Pilot Demo mode and unit tests.

---

## 2. Production Hardening Fixes Applied During This Audit
1. **Runtime Library Version Query (`nativeGetEngineInfo`):** Replaced the static string literal with live C library queries: `baresip_version()`, `sys_libre_version_get()`, `OpenSSL_version(OPENSSL_VERSION)`, and `opus_get_version_string()`.
2. **Enforced TLS Server Certificate Validation:** Added `sip_verify_server yes` alongside `sip_cafile` (`AndroidCAStore` exported to `filesDir/ca-bundle.pem`) so TLS connections reject untrusted/self-signed certificates.
3. **Quoted AOR Credentials & Wazo `mobility=mobile` Parameter:** Quoted `auth_user="..."` and `auth_pass="..."` so special characters in generated SIP passwords do not break Baresip AOR parsing, and added `uag_set_extra_params("mobility=mobile")` for Wazo's `wazo_sip_mobility` mechanism.
4. **RFC 3261 URI Normalization (`format_sip_uri`):** Normalized bare extensions/numbers (e.g., `102`, `+18145550100`) to `sip:<target>@<sip_domain>;transport=<sip_transport>` in both `nativePlaceCall` and `nativeBlindTransfer`.
