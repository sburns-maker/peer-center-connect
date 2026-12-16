# Peer Center Connect — Development Status

**Last Updated:** 2026-12-16  
**Repository:** `/Users/seanburns/.gemini/antigravity/scratch/peer-center-connect`  
**Target Platforms:** Android (API 24+ / Android 7.0+) & iOS (iOS 15.0+)  
**Framework:** Flutter (Dart) + Native Platform Bridges (Kotlin / Swift)

---

## Current Phase
- [x] Phase 1: Infrastructure inspection & SIP engine licensing evaluation
- [x] Phase 2: Native application architecture & integration contract design
- [x] Phase 3: Flutter UI, theme, authentication & secure provisioning
- [x] Phase 4: Core calling, audio routing, hold, transfer & multi-call handling
- [x] Phase 5: Native incoming-call reliability (CallKit, PushKit, Android Telecom, FCM)
- [x] Phase 6: Voicemail, staff directory, United Way pilot dataset & messaging stub
- [x] Phase 7: Automated unit & widget test suites written (pending Flutter SDK execution)
- [x] Phase 8: Deployment docs, pilot plan & repository checkpoint committed

---

## Key Architectural Decisions
1. **SIP Engine Selection:** **Baresip** (`BSD-3-Clause`) selected over Linphone (`AGPLv3` / paid proprietary) and PJSIP (`GPLv2+` / paid proprietary) for zero per-user or annual SDK licensing fees in a commercial multi-tenant app, modular C footprint, SIP over TLS + SRTP/DTLS-SRTP support, and RFC 3840 `mobility` contact parameter compatibility with Wazo (`wazo_sip_mobility`).
2. **Abstraction Layer:** Flutter communicates with native calling/SIP via a typed `SipEngineBridge` (`MethodChannel` + `EventChannel`). A `MockSipEngine` is included in Dart for deterministic automated testing and offline United Way pilot demonstration without touching production Wazo/Telnyx.
3. **Push-to-Wake Architecture:** Designed around Wazo's `wazo-auth` (`mobile: true` token) + `wazo-webhookd` -> APNs PushKit (iOS) / FCM high-priority data message (Android) -> CallKit / Android `ConnectionService` -> ephemeral SIP TLS `REGISTER` with `mobility` flag.
4. **Environment Notes (Local Machine):**
   - `flutter`, `dart`, `java`, `adb`, and full `Xcode.app` (only Apple CommandLineTools are active) are **not installed** on this build machine.
   - Therefore, Dart/Flutter compilation, `flutter test`, Android APK assembly, and iOS Xcode builds are **unverified locally** and documented in `docs/DEPLOYMENT_AND_BUILD_GUIDE.md` for execution on a configured build runner.

---

## Resume Instructions for Next Developer / Agent
1. Ensure Flutter SDK (3.24+), Android SDK + JDK 17, and Xcode 15+ (on macOS) are installed.
2. Run `flutter pub get` and `flutter test` from the repository root.
3. Review `docs/BACKEND_INTEGRATION_CONTRACT.md` before wiring live Peer Center HQ / Wazo endpoints.
4. Review `docs/UNITED_WAY_PILOT_PLAN.md` for the disposable pilot configuration.
