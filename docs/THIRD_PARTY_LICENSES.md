# Third-Party Dependencies & Distribution Licensing

All native C libraries and Dart/Android packages compiled into **Peer Center Connect** use permissive open-source licenses compatible with closed-source commercial multi-tenant distribution on Google Play and Apple App Store, with **$0 per-user or annual SDK fees**.

## Native C / Android NDK Libraries (Compiled Statically into `libpeercenter_sip.so`)

| Component | Version | License | Role |
| :--- | :--- | :--- | :--- |
| **baresip** (`baresip/baresip`) | `v4.14.0` | **BSD-3-Clause** | Modular SIP User-Agent, call state machine, hold/transfer, DTMF, OpenSL ES audio driver |
| **libre** (`baresip/re`, includes `rem`) | `v4.14.0` | **BSD-3-Clause** | Asynchronous event loop, SIP/TLS transport, SDP, ICE/STUN/TURN, RTP/SRTP, media utilities |
| **Opus** (`xiph/opus`) | `1.5.2` | **BSD-3-Clause** | Royalty-free wideband audio codec |
| **OpenSSL** (`openssl/openssl`) | `3.3.2` | **Apache-2.0** | TLS 1.2/1.3 SIP transport encryption and SRTP/DTLS-SRTP cryptography |

## Android / Kotlin Dependencies

| Package | Version | License | Role |
| :--- | :--- | :--- | :--- |
| `androidx.core:core-ktx` | `1.13.1` | Apache-2.0 | Android core & Telecom compatibility helpers |
| `com.google.firebase:firebase-messaging` | `24.1.0` | Apache-2.0 | FCM v1 push-to-wake receiver for incoming VoIP calls |
| `androidx.security:security-crypto` | `1.1.0-alpha06` | Apache-2.0 | Android Keystore-backed `EncryptedSharedPreferences` |

## Flutter / Dart Dependencies (Key Direct Dependencies)

| Package | Version | License | Role |
| :--- | :--- | :--- | :--- |
| Flutter SDK | `3.50.1` | BSD-3-Clause | Cross-platform UI & native platform channels |
| `http` | `^1.2.2` | BSD-3-Clause | Peer Center HQ & Wazo REST API client |
| `flutter_secure_storage` | `^9.2.2` | BSD-3-Clause | Keychain / Keystore credential storage |
| `shared_preferences` | `^2.3.2` | BSD-3-Clause | Non-sensitive local UI preferences |
| `permission_handler` | `^11.3.1` | MIT | Runtime microphone/notifications/Bluetooth permissions |
| `intl` | `^0.19.0` | BSD-3-Clause | Date/time formatting |
| `uuid` | `^4.5.1` | MIT | Call & device identifier utilities |

## License Compliance Notes
- Retain the BSD-3-Clause, MIT, and Apache-2.0 copyright notices in the app's Open Source Licenses view / documentation when distributing binaries.
- No GPL, LGPL, or AGPL libraries are linked into Peer Center Connect.
- No patent-encumbered audio codecs (e.g., G.729) are compiled into the Baresip build.
