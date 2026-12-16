# Deployment, Build & Physical-Device Validation Guide

## 1. Prerequisites
- **Flutter SDK:** 3.24+ (`flutter --version`)
- **Android:** JDK 17, Android SDK (API 34, NDK r26+ for Baresip C build), Gradle 8+
- **iOS (macOS only):** Xcode 15+, CocoaPods (`pod --version`), Apple Developer account (for PushKit / CallKit entitlements & TestFlight)

---

## 2. Building Android Test APK
```bash
cd /Users/seanburns/.gemini/antigravity/scratch/peer-center-connect
flutter pub get
flutter test
flutter build apk --debug   # or --release with signing keystore
```
Output APK: `build/app/outputs/flutter-apk/app-debug.apk` (or `app-release.apk`).

### Android Native Requirements
- `android/app/google-services.json` (from Firebase project for FCM)
- Permissions in `AndroidManifest.xml`: `INTERNET`, `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS`, `BLUETOOTH_CONNECT`, `MANAGE_OWN_CALLS`, `POST_NOTIFICATIONS`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_PHONE_CALL`, `USE_FULL_SCREEN_INTENT`.

---

## 3. Building iOS & TestFlight Distribution
```bash
cd /Users/seanburns/.gemini/antigravity/scratch/peer-center-connect
flutter pub get
cd ios && pod install && cd ..
flutter build ipa --export-options-plist=ios/ExportOptions.plist
```
1. Open `ios/Runner.xcworkspace` in Xcode.
2. Select your Development / Distribution Team.
3. Enable Capabilities:
   - **Push Notifications**
   - **Background Modes**: `Voice over IP`, `Audio, AirPlay, and Picture in Picture`, `Background fetch`, `Remote notifications`
4. Archive (`Product > Archive`) and upload to **App Store Connect / TestFlight**.

---

## 4. OS Restrictions & Force-Closed Behavior
- **iOS:** PushKit VoIP pushes **can** wake a suspended or terminated app, **provided** the app reports an incoming call to `CXProvider.reportNewIncomingCall` synchronously in `didReceiveIncomingPushWith`. iOS 13+ strictly terminates/throttles apps that fail to report a CallKit call on a VoIP push. If the user explicitly force-swipes the app away, PushKit still wakes the app on iOS, though background SIP `REGISTER` must complete within seconds.
- **Android:** High-priority FCM data messages wake the app even when backgrounded or killed by the system. However, some OEMs (Xiaomi MIUI, Samsung aggressive battery optimization, Huawei) block background starts after a user **force-stops** the app from System Settings until the user re-opens it. The app includes a battery-optimization exemption prompt in Settings.

---

## 5. Remaining Physical-Device Validation Checklist
- [ ] Cold-boot + locked-screen incoming call on iOS (PushKit -> CallKit)
- [ ] Cold-boot + locked-screen incoming call on Android (FCM -> Telecom `ConnectionService`)
- [ ] Older Android device (API 26–29) audio latency & battery drain test
- [ ] Wi-Fi to LTE/5G handoff during active call
- [ ] Bluetooth headset + speakerphone + earpiece switching mid-call
- [ ] Simultaneous ring with Yealink desk phone (verify no ghost ringing)
- [ ] Real Telnyx PSTN inbound/outbound Caller ID verification
