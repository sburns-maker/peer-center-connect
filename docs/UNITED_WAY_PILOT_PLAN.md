# United Way of the Southern Alleghenies — Pilot Deployment Plan

## 1. Customer Profile (Reference)
- **Organization:** United Way of the Southern Alleghenies
- **Offices:** 2 physical office locations (Johnstown Main Office & Somerset Regional Office)
- **Scale:** 14 staff users, 13 telephone numbers (DIDs), 6 mobile softphone users, existing Yealink SIP desk phones, shared main-line / ring-group routing.
- **Current System:** GoTo Connect (to be replaced **only after** pilot validation and explicit number-porting approval).

> **Safety Rule:** During development and pilot Phase 1, **do NOT port United Way's production numbers** or alter their live GoTo Connect routing. All pilot testing uses **disposable test extensions and temporary Telnyx test DIDs**.

---

## 2. Pilot Rollout Phases

### Phase A: Disposable Sandbox & Mock Pilot (Current)
- App ships with a built-in **United Way Pilot Demo Tenant** (`uwsa-pilot`) containing:
  - 2 office locations (Johnstown Main, Somerset Office)
  - 14 staff directory entries (extensions `101`–`114`, 6 flagged as mobile softphone users)
  - 13 assigned DIDs (using non-routable `555-01xx` RFC 2606 test numbers in demo mode)
  - Shared ring groups (Main Reception `200`, Donor Services `201`, 211 / Helpline Escalation `202`)
- Enables full UI, call-flow, transfer, hold, and voicemail walkthroughs without touching production Wazo/Telnyx.

### Phase B: Isolated Wazo Test Tenant + Temporary Telnyx DIDs
1. Provision a new isolated Wazo tenant (`uwsa-test`) on staging/self-hosted Wazo.
2. Assign 2–3 temporary Telnyx test DIDs to `uwsa-test` (no impact on production).
3. Create 6 mobile softphone lines (`wazo-confd` PJSIP with `wazo_sip_mobility`) + 2 test Yealink desk phones.
4. Configure `wazo-auth` mobile push credentials (FCM + APNs) and `wazo-webhookd`.
5. Distribute Android test APK (Firebase App Distribution / internal track) and iOS TestFlight build to 3–6 internal testers.

### Phase C: Physical-Device Validation Gate (Required Before Cutover)
Verify on real iOS (iPhone) and Android (including an older Android 9/10 device):
- Incoming call while app is foreground, background, screen-locked, and force-stopped (documenting OEM battery-saver caveats).
- Simultaneous ring: Yealink desk phone + mobile softphone; answering on Yealink cancels mobile ringing cleanly (no ghost ring / false missed call).
- Wi-Fi <-> Cellular handoff mid-call.
- Outbound call displays authorized temporary Telnyx business DID, never personal cell number.
- Blind & attended transfer between mobile softphone and Yealink desk phone.
- Voicemail playback, mark-read, delete, and callback.

### Phase D: Production Cutover (Only After Explicit Sign-Off)
1. Port or forward the 13 production DIDs to Telnyx / Wazo during scheduled maintenance window.
2. Provision the 14 production extensions, 6 mobile softphone enrollments, and Yealink auto-provisioning.
3. Verify E911 dispatchable addresses for both Johnstown and Somerset offices on Telnyx.
