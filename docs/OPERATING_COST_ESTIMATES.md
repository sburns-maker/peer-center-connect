# Operating Cost Estimates

## 1. Software & SDK Licensing
| Component | License | Recurring Cost |
| :--- | :--- | :--- |
| **Flutter SDK & Dart packages** | BSD-3-Clause / MIT | **$0** |
| **Baresip SIP Engine** | BSD-3-Clause | **$0** (no per-user or annual SDK fee) |
| **Opus / G.711 / G.722 Codecs** | Royalty-free | **$0** |
| **Firebase Cloud Messaging (FCM)** | Google Cloud (Spark/Free tier) | **$0** |
| **Apple PushKit / APNs** | Included with Apple Developer | **$0** |

## 2. App Store & Distribution Fees
| Item | Cost | Notes |
| :--- | :--- | :--- |
| **Apple Developer Program** | **$99 / year** | Required for iOS PushKit entitlements, TestFlight, and App Store distribution |
| **Google Play Console** | **$25 one-time** | Required for Android Play Store distribution |

## 3. Existing Infrastructure (Already Owned)
- **Self-Hosted Wazo Platform:** Existing server hosting cost (no per-seat software license).
- **Peer Center HQ:** Existing web platform hosting.
- **Telnyx SIP Trunking:** Existing metered/channel pricing (~$1/mo per DID + per-minute usage, already active for Peer Center HQ).

## 4. Comparison vs. GoTo Connect (United Way Pilot Context)
- **Current GoTo Connect (14 seats):** Typically ~$24–$32/user/month = **~$336–$448/month** (~$4,000–$5,375/year).
- **Peer Center Connect + Wazo + Telnyx:** **$0/user/month** mobile app licensing; only existing Wazo hosting + Telnyx DID/minute usage + $99/yr Apple Developer fee across **all** nonprofit tenants.
