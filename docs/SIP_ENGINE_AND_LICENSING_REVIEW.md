# SIP Engine & Dependency Licensing Review

## Objective
Select a production-grade SIP and media engine for **Peer Center Connect** (a commercial, multi-tenant mobile business telephone application for Android and iOS) that integrates with **self-hosted Wazo (Asterisk `res_pjsip`)** and **Telnyx SIP trunking**, while avoiding paid proprietary SDKs or per-user licensing fees.

---

## Candidate Evaluation Matrix

| Criterion | **Baresip (`libbaresip` + `libre`)** | **Linphone SDK (`liblinphone`)** | **PJSIP (`pjproject`)** | **WebRTC + SIP/WSS (`flutter_webrtc` + `sip_ua`)** |
| :--- | :--- | :--- | :--- | :--- |
| **License** | **BSD-3-Clause** (Permissive) | **AGPLv3** or Paid Commercial | **GPLv2+** or Paid Commercial | **BSD-3-Clause** (`flutter_webrtc`) + **MIT** (`sip_ua`) |
| **Closed-Source Commercial Use** | **$0** (retain copyright notice) | Requires custom quote from Belledonne Communications (AGPL forces full source disclosure) | Requires custom quote from Teluu (historically ~£7,500/yr royalty-free; GPL forces source disclosure) | **$0** |
| **Per-User Fees** | **$0** | None on proprietary quote (custom) | None (royalty-free commercial) | **$0** |
| **Wazo Compatibility** | **High** — Native SIP over TLS (`sips:`), SRTP/DTLS-SRTP, RFC 3840 `mobility` contact parameter for `wazo_sip_mobility`, Opus/G.711/G.722 | **High** — Mature SIP/TLS/SRTP stack | **Very High** — Asterisk itself uses PJSIP | **Moderate** — Requires `webrtc` endpoint template in `wazo-confd`; heavy ICE/STUN/TURN |
| **Background & Push Reliability** | **High** — Lightweight C99 stack; fast cold-start `REGISTER` on CallKit/FCM wake | **Very High** — Built-in push-notification & CallKit helpers | **High** — Fast startup when paired with native CallKit/Telecom | **Poor-to-Moderate** — WebSocket + ICE gathering on background wake is slow and battery-heavy |
| **Battery Consumption** | **Low** — Drops persistent socket when backgrounded; wakes via APNs/FCM | **Low** — Push-driven | **Low** — Push-driven | **High** — Long-lived WSS + ICE keepalives drain battery |
| **Security** | TLS 1.2/1.3, SRTP (SDES), DTLS-SRTP, ZRTP | TLS, SRTP, ZRTP | TLS, SRTP | DTLS-SRTP, WSS |
| **Maintenance Effort** | **Moderate** — Requires thin JNI (Android) & Swift/C (iOS) bridge | **Low** (if paid), High legal risk if AGPL | **Moderate** (if paid), High legal risk if GPL | **Low** |

---

## Decision: **Baresip (`BSD-3-Clause`) behind `SipEngineBridge`**

1. **Zero Licensing Cost & Zero Copyleft Risk:** Baresip is BSD-3-Clause licensed, allowing commercial multi-tenant distribution on Google Play and Apple App Store without open-sourcing Peer Center Connect or paying annual/per-user SDK fees.
2. **Wazo Mobility Alignment:** Wazo's Asterisk `res_pjsip` stack uses the `wazo_sip_mobility` mechanism (RFC 3840 `mobility` contact parameter) to distinguish mobile endpoints from desk phones (e.g., Yealink). Baresip supports custom contact parameters and fast TLS `REGISTER` on push wake.
3. **Clean Abstraction (`SipEngineBridge`):** All SIP signaling and audio routing in Flutter pass through `lib/core/sip/sip_engine_bridge.dart`. If Peer Center ever chooses to purchase a commercial PJSIP or Linphone license in the future, only the native platform adapter needs to be swapped—zero UI or business-logic changes are required.
4. **Codec Licensing Note:**
   - **Opus** (BSD-3-Clause, royalty-free) — Primary wideband codec.
   - **G.711 μ-law / A-law (PCMU/PCMA)** — Unencumbered, universal PSTN/Telnyx compatibility.
   - **G.722** — Unencumbered wideband fallback for Yealink desk phones.
   - Avoid patent-encumbered codecs (e.g., G.729) unless explicitly licensed.
