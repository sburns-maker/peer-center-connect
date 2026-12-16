# Peer Center Connect

Production-oriented Flutter mobile business telephone application for Android and iOS, integrating with **Peer Center HQ** (`peercenterhq.com`), self-hosted **Wazo** (`wazo-auth`, `wazo-confd`, `wazo-calld`, `wazo-dird`, `wazo-call-logd`, `wazo-webhookd`), and **Telnyx** SIP trunking.

## Key Features
- **Zero-Config Provisioning:** Sign in with Peer Center HQ credentials or an organization invitation; extension and authorized business Caller ID are provisioned automatically.
- **SIP Engine Architecture:** Uses **Baresip (`BSD-3-Clause`)** behind `SipEngineBridge` for zero per-user/annual SDK fees, SIP over TLS, SRTP, and Wazo `wazo_sip_mobility` push-to-wake compatibility.
- **Native Call Reliability:** iOS **CallKit + PushKit** (`ios/Runner/AppDelegate.swift`) and Android **Telecom `ConnectionService` + FCM** (`android/app/src/main/kotlin/com/peercenter/connect/`), with anti-ghost-ringing cancellation when answered on a desk phone (e.g., Yealink).
- **5-Tab Business Phone UX:** Home, Calls, Keypad, Contacts (staff directory + optional local-only personal contacts), Voicemail, plus Settings & Admin Console.
- **United Way Pilot Sandbox:** Built-in disposable demo organization (`uwsa-pilot`: 2 offices, 14 staff, 13 test DIDs, 6 mobile softphones).

## Documentation
- [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md)
- [docs/SIP_ENGINE_AND_LICENSING_REVIEW.md](docs/SIP_ENGINE_AND_LICENSING_REVIEW.md)
- [docs/BACKEND_INTEGRATION_CONTRACT.md](docs/BACKEND_INTEGRATION_CONTRACT.md)
- [docs/SECURITY_ARCHITECTURE.md](docs/SECURITY_ARCHITECTURE.md)
- [docs/OPERATING_COST_ESTIMATES.md](docs/OPERATING_COST_ESTIMATES.md)
- [docs/UNITED_WAY_PILOT_PLAN.md](docs/UNITED_WAY_PILOT_PLAN.md)
- [docs/DEPLOYMENT_AND_BUILD_GUIDE.md](docs/DEPLOYMENT_AND_BUILD_GUIDE.md)
