# TrueAngle: App Store Connect submission pack (draft)

Everything here is copy/paste material for App Store Connect. Field limits are enforced by
`scripts/check_release_metadata.py` (runs in CI). **Nothing here has been submitted.**

| ASC field | Where | Notes |
|---|---|---|
| Name / Subtitle / Keywords / Promo text / Description / What's New | `en-US/*.txt`, `ko/*.txt` | en-US primary, ko localization |
| Category | Primary: **Utilities** · Secondary: **Productivity** | |
| Price | **Free** app + non-consumable IAP `com.jaekwang.anglefinder.pro` at **US $4.99 (Tier 5)** | Other territories: use Apple's auto-equalised prices |
| Age rating | **4+** (no objectionable content, no web access, no UGC) | answer all questionnaire items "None" |
| App Privacy | **Data Not Collected** | matches `Resources/PrivacyInfo.xcprivacy` (no tracking, no collected data types; UserDefaults reason CA92.1) |
| Privacy Policy URL | `en-US/privacy_url.txt`, `ko/privacy_url.txt` (GitHub Pages, live, HTTP 200) | pages are generated from `privacy-policy.md`; **the contact email on them is still `TODO: contact email`** |
| Support URL | `en-US/support_url.txt`, `ko/support_url.txt` (GitHub Pages, live) | **TODO (needs user):** real contact email on the page, and replace `AppInfo.feedbackEmail` in `AngleFinderApp.swift` (currently `support@example.com`) |
| Export compliance | `ITSAppUsesNonExemptEncryption = false` is already in Info.plist | no custom crypto |
| Review notes | `review-notes.md` | |
| Screenshots | `screenshot-plan.md` | 6.9" (1320x2868) required; 6.5" optional. Demo-scene captures: `scripts/capture_screenshots.sh` (CI artifact `trueangle-screenshots`) |

## Pre-submission checklist (needs a Mac + Apple Developer account)

1. Set `DEVELOPMENT_TEAM` in `project.yml`, regenerate with `xcodegen generate`.
2. Create the app record + the IAP product in ASC (same product ID, $4.99, display name "TrueAngle Pro").
3. Archive with Xcode 26+ (Apple's current upload requirement), upload to TestFlight.
4. Sandbox test: buy, cancel, restore on a fresh install, ask-to-buy (pending).
5. Real-device pass: camera permission denied/allowed, live protractor, level + calibration, save to Photos.
6. Fill privacy policy + support URLs, upload screenshots, attach IAP to the version, submit.
