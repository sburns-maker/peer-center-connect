# Security & Privacy Architecture

## 1. Transport & Media Encryption
- **API Traffic:** HTTPS (TLS 1.2+ / 1.3) with strict certificate validation. Optional certificate pinning support per deployment environment.
- **SIP Signaling:** Mandatory **SIP over TLS (`sips:` / port 5061)** for production Wazo/Telnyx connections; unencrypted UDP/TCP SIP disabled in release builds.
- **Media:** **SRTP (SDES / DTLS-SRTP)** required for voice media.

## 2. Credential & Session Security
- **Platform Secure Storage:**
  - **iOS:** Keychain Services (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) — allows background PushKit wakeups while preventing iCloud backup/migration of SIP secrets.
  - **Android:** Android Keystore-backed `EncryptedSharedPreferences` (AES-256-GCM).
- **No Hard-Coded Secrets:** Zero API keys, SIP passwords, or tenant tokens in source code or build artifacts.
- **Session Expiration & Revocation:** Short-lived access tokens + refresh rotation; immediate local wipe on `401` or remote revocation.

## 3. Multi-Tenant Isolation
- Every API request and local cache key is scoped by `tenant_id`.
- Switching or signing out of an organization purges local call history, voicemail cache, and directory cache for that tenant.
- Administrative endpoints require explicit `admin` role claims and are isolated from standard `member` views.

## 4. Privacy & Health/Recovery-Adjacent Safeguards
- **No Unnecessary Telemetry:** No third-party ad/analytics SDKs.
- **No External AI Processing:** Call audio, voicemails, and caller metadata are never sent to external AI transcription or analytics services.
- **No Call Recording by Default:** Local call recording is disabled.
- **Sanitized Logging & Notifications:**
  - Debug logs redact phone numbers, SIP URIs, tokens, and caller names in release builds.
  - Lock-screen notifications support privacy mode (e.g., hiding caller details when configured).
- **Personal Contacts:** Optional, explicit OS permission prompt; personal contacts are **never** uploaded to Peer Center HQ or Wazo servers.
- **HIPAA Note:** Peer Center Connect is designed with privacy-by-default principles suitable for nonprofits handling sensitive recovery/health communications, **but no HIPAA compliance claim is made** without a formal BAA, risk assessment, and end-to-end infrastructure audit.

## 5. Toll Fraud & Abuse Prevention
- Outbound PSTN dialing is authorized server-side by Wazo/Telnyx dialplans per tenant and user permissions.
- Client enforces normalized E.164 / internal extension formatting and blocks malformed SIP URI injection.
- Rate limiting on authentication and provisioning endpoints enforced at Peer Center HQ.

## 6. Emergency Calling (E911) Limitations — Explicit Disclosure
- **Mobile VoIP emergency calling (911/112) is NOT equivalent to native cellular emergency calling.**
- VoIP depends on internet connectivity, battery power, and statically registered Telnyx/Wazo E911 dispatchable addresses (which may reflect an office address rather than the user's mobile GPS location).
- **App Behavior:** The UI displays a clear emergency calling notice in Settings and during onboarding, and offers a one-tap handoff to the device's **native cellular dialer** (`tel:911`) when dialing emergency numbers on a cellular-capable device.
