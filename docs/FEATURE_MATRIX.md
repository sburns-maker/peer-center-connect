# Peer Center Connect — 1.0 Feature Matrix

This matrix explicitly separates **Compiled / Implemented** functionality, **Simulated (Pilot Demo)** behavior, **Verified Automated Tests**, and **Blocked / Pending Physical-Device & Server Integration**.

| Capability | Implementation Status | Test / Verification Status | Notes / Blockers |
| :--- | :--- | :--- | :--- |
| **Official Peer Center Branding (Icons & Splash)** | **Implemented** | **Verified in APK** (`unzip -l`) | Official icon & wordmark fetched from `peercenterhq.com`; generated Android adaptive + mipmap + splash + iOS `AppIcon` assets. |
| **Home 2-Column Favorites, Org Name & Presence (`Available` / `Away` / `DND`)** | **Implemented** | **Tested** (`v1_features_test.dart`, screenshots) | DND automatically rejects incoming calls in `CallController`. Live Wazo `chatd` presence sync requires live Wazo token. |
| **Demo Mode vs. Live Service Indicator** | **Implemented** | **Tested** (`v1_features_test.dart`, screenshots) | Top amber strip + Demo banner clearly distinguish `MockSipEngine` from live `MethodChannelSipEngine`. |
| **Samsung-Style 3×2 Active Call Grid** (`Mute`, `Keypad`, `Speaker`, `Bluetooth`, `Hold`, `Transfer`) | **Implemented** | **Tested** (`v1_features_test.dart`, screenshot `07_active_call.png`) | Separate Speaker (Speaker <-> Earpiece) and Bluetooth picker; live `MM:SS` duration timer; high-contrast Business Line pill. |
| **Minimize Active Call & Return Banner** | **Implemented** | **Tested** (`v1_features_test.dart`) | Android Back or top-left arrow minimizes call to persistent teal bar above the 5 tabs without disconnecting. |
| **Bluetooth Enumeration & Selection** | **Implemented** (`AudioRouteManager.kt` + `CallController`) | **Unit-tested with mock** (`v1_features_test.dart`) | Enumerates real `TYPE_BLUETOOTH_SCO` / `TYPE_BLE_HEADSET` on Android; **physical-device audio test pending**. |
| **Proximity Sensor Screen-Off** | **Implemented** (`ProximitySensorController.kt`) | **Unit-tested** (`MockSipEngine`); **hardware pending** | Acquires `PROXIMITY_SCREEN_OFF_WAKE_LOCK` on active earpiece calls; releases on speaker/BT/hold/hangup. |
| **Native Baresip NDK SIP Engine** (TLS, SRTP, Opus, G.711, Hold, DTMF, Blind/Attended Transfer) | **Implemented & Compiled** (`libpeercenter_sip.so`) | **Symbols verified** (`llvm-nm`) & MethodChannel unit-tested | **Blocked on live Wazo test credentials & TLS server** for real SIP signaling & PSTN audio verification. |
| **Multi-Line Authorized Caller ID** | **Implemented** (`AuthorizedLine`, Keypad selector) | **Tested** (`v1_features_test.dart`) | Strictly rejects unauthorized line IDs; live Wazo `P-Preferred-Identity` routing requires staging Wazo config. |
| **Call Waiting, Swap & Merge** | **Implemented** (`CallController` + `ActiveCallScreen`) | **Tested** (`v1_features_test.dart`) | Swap puts active call on hold & resumes held call; 3-way audio mixing on Wazo depends on `wazo-confd` bridge. |
| **Android Telecom & FCM Lock-Screen Wake / Anti-Ghost-Ringing** | **Implemented** (`PeerCenterConnectionService.kt`, `PeerCenterFirebaseService.kt`) | **Payload harness tested** (`test_mock_hq_server.py`) | **Blocked on Firebase `google-services.json` & staging Wazo `wazo-webhookd` setup** for live wake tests. |
| **iOS CallKit & PushKit Bridge** | **Implemented** (`AppDelegate.swift`, `Info.plist`) | **CI workflow ready** (`ios.yml`) | **Blocked locally** — `Xcode.app` & CocoaPods are not installed on this Mac; Baresip XCFramework pending macOS Xcode build. |
| **Voicemail Audio Playback & `*98` Greeting** | **Implemented** (`VoicemailAudioPlayer.kt` + `VoicemailTab`) | **Compiled in APK** | Streams Wazo recording URLs with auth headers; plays generated WAV in Demo Mode. |
| **Searchable Compact Call History & Contacts + Local-Only Contacts** | **Implemented** (`CallsTab`, `ContactsTab`, `LocalContactsBridge.kt`) | **Tested** (`v1_features_test.dart`) | `READ_CONTACTS` is optional and never uploaded to Peer Center HQ or Wazo. |
| **Telnyx Business SMS/MMS Module** | **Gated / Disabled** | N/A | Intentionally disabled until Telnyx 10DLC campaign registration & org authorization. |
| **Log Redaction & Secure Storage** | **Implemented** (`LogRedactor`, `EncryptedSharedPreferences`, Keychain) | **Tested** (`v1_features_test.dart`) | Masks bearer tokens, SIP passwords, and phone numbers. |
