# iOS Compilation & Signing Guide (Free vs. Paid Apple Developer)

No purchases were made during this phase. This guide documents how to compile and test Peer Center Connect on iOS locally without spending money, and what changes when preparing TestFlight / App Store distribution.

---

## 1. Local macOS Prerequisites (Free)
1. Install **Xcode** (15+) from the Mac App Store (free) and select it:
   ```bash
   sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
   sudo xcodebuild -runFirstLaunch
   ```
2. Install **CocoaPods** (`brew install cocoapods`).
3. Run:
   ```bash
   flutter pub get
   cd ios && pod install && cd ..
   ```

---

## 2. Free Local Device Testing (Personal Team — \$0)
- In Xcode (`open ios/Runner.xcworkspace`), select **Runner -> Signing & Capabilities**, sign in with any free Apple ID (Personal Team), and choose a unique bundle identifier (e.g. `com.peercenter.connect.dev`).
- **What works with a Free Personal Team:**
  - Full UI, Pilot Demo mode, foreground SIP/CallKit UI, microphone permissions, and 7-day USB sideloading to your own iPhone.
- **What Apple restricts on a Free Personal Team:**
  - `aps-environment` (PushKit VoIP background pushes) and TestFlight distribution are **not** available without an enrolled Apple Developer Program membership (\$99/year).

---

## 3. Production & TestFlight Requirements (\$99/yr Apple Developer Program)
When ready for TestFlight & background PushKit VoIP ringing:
1. Enroll in the Apple Developer Program (\$99/yr — waived for eligible US 501(c)(3) nonprofits via Apple's Nonprofit Fee Waiver if United Way or Peer Center applies under a qualifying nonprofit entity).
2. Enable **Push Notifications** and **Background Modes (`voip`, `audio`, `fetch`, `remote-notification`)** on the App ID `com.peercenter.connect`.
3. Generate an **APNs VoIP Services Certificate** (`.p12`) or token key (`.p8`) in Apple Developer Portal and upload it to Wazo `wazo-auth` (`/0.1/external/mobile/config`).
4. Cross-compile `libre` + `baresip` + `OpenSSL` + `Opus` as an `XCFramework` (`ios-arm64` + `ios-arm64_x86_64-simulator`) and link into `ios/Runner/` alongside `AppDelegate.swift`.
5. Build unsigned/signed archives via `.github/workflows/ios.yml` (`flutter build ios --no-codesign`) or `flutter build ipa`.
