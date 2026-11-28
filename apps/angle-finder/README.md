# TrueAngle: Photo Protractor (`apps/angle-finder`)

Precision angle finder for iPhone — live camera protractor, 3-point photo angle
measurement and an inclinometer / bubble level.

- **Bundle ID:** `com.jaekwang.anglefinder` · **Display name:** TrueAngle · **iOS 17.0+**
- **Stack:** SwiftUI + `@Observable`, AVFoundation, CoreMotion, PhotosUI, StoreKit 2
- **Zero** third-party SDKs, **zero** backend / analytics / accounts → 100% offline,
  App Privacy label **"Data Not Collected"**, operating cost **$0**.
- **Monetization:** single Non-Consumable IAP `com.jaekwang.anglefinder.pro` —
  **$4.99 one-time** · No Subscription · 100% Offline.

## Free vs Pro

| Feature | Free | Pro ($4.99 once) |
| --- | :---: | :---: |
| Live camera protractor, degree (°) readout, freeze frame | ✅ always | ✅ |
| Inclinometer / bubble level with haptics (0°/45°/90°) | ✅ | ✅ |
| Gallery photo angle measurement | 3 photos | Unlimited |
| Built-in sample photo (never consumes quota) | ✅ | ✅ |
| Zero Calibration save/apply | — | ✅ |
| Units: rad, % slope · Reflex angle (360° − θ) | — | ✅ |
| High-res, watermark-free annotated image Save / Share | — | ✅ |

**Paywall rule:** never on launch. `ProPaywallSheet` appears only when the user
imports a 4th photo, taps Zero Calibration, picks a Pro unit / reflex angle, or taps
Save/Share. **Review prompt:** native `requestReview` only after ≥ 2 completed
measurements, at most once per app version and once per session.

## Layout

```
apps/angle-finder/
├── project.yml                 # XcodeGen spec (TrueAngle app + TrueAngleCore framework + TrueAngleTests)
├── Package.swift               # SwiftPM: TrueAngleCore (pure Swift) + tests
├── Resources/
│   ├── AngleFinder.storekit    # local StoreKit 2 config ($4.99 Non-Consumable)
│   ├── Localizable.xcstrings   # String Catalog (en source + ko)
│   └── Assets.xcassets/        # AppIcon, AccentColor
├── Sources/
│   ├── App/                    # AngleFinderApp, RootTabView, PaywallCoordinator
│   ├── Core/
│   │   ├── Onboarding/         # OnboardingStore, OnboardingFlow (TrueAngleCore)
│   │   ├── Geometry/           # AngleMath, CoordinateMapper        (TrueAngleCore)
│   │   ├── Sensors/            # CalibrationStore, MotionMath (TrueAngleCore) + MotionEngine (CoreMotion)
│   │   ├── Store/              # ProFeature, FreeQuotaStore, ReviewPromptPolicy (TrueAngleCore) + StoreManager (StoreKit 2)
│   │   ├── Camera/             # CameraSessionManager, CameraPreviewView (AVFoundation)
│   │   └── Export/             # AngleImageRenderer, SamplePhotoGenerator (UIKit)
│   └── Features/
│       ├── LiveCamera/         # LiveCameraView, ProtractorOverlayView
│       ├── Inclinometer/       # InclinometerView (side tilt + bubble level)
│       ├── PhotoMeasure/       # PhotoMeasureView, MagnifierLoupeView, ImageDownsampler, PhotoLibrarySaver
│       ├── Onboarding/         # OnboardingView (first-run tour)
│       ├── Paywall/            # ProPaywallSheet
│       └── Settings/           # SettingsSheet
├── appstore/                   # App Store Connect pack: en-US + ko metadata, review notes, screenshot plan, privacy policy draft
├── scripts/check_release_metadata.py   # static release checks (Info.plist strings, privacy manifest, StoreKit, ko strings, metadata limits)
└── Tests/TrueAngleCoreTests/   # XCTest (runs via `swift test` and the Xcode test target)
```

`TrueAngleCore` is Foundation-only (no UIKit/CoreGraphics), so its logic is tested on
macOS **and** Linux. In Xcode the same files build the `TrueAngleCore` framework target
(embedded in the app and used by `TrueAngleTests`); the app target excludes them from its
own sources (see `project.yml`), so `import TrueAngleCore` works identically everywhere.

## Build & run (Xcode 15.4+ / 16, macOS)

```bash
brew install xcodegen          # once
cd apps/angle-finder
xcodegen generate              # creates TrueAngle.xcodeproj (git-ignored)
open TrueAngle.xcodeproj
```

1. Select the **TrueAngle** scheme, set your Team under *Signing & Capabilities*.
2. Run on a device for camera + motion sensors. In the Simulator the Camera tab shows a
   grid fallback (overlay still works) and the Level tab shows "sensors unavailable" —
   use **Photo → Try the Sample Photo** to exercise measurement without any permission.

## Unit tests

```bash
cd apps/angle-finder
swift test                                   # macOS
swift test -Xswiftc -use-ld=lld              # Linux (works around a libswiftObservation link bug with GNU ld)
```

Or in Xcode: **Product → Test** (⌘U) on the `TrueAngle` scheme (`TrueAngleTests` target).

Covered: `AngleMath` (interior/reflex, snapping ±1.5°, slope, formatting),
`CoordinateMapper` (aspect-fit, zoom 1–5x, anchored zoom, pan clamping, round trips),
`CalibrationStore`, `FreeQuotaStore`, `ReviewPromptPolicy`, `MotionMath`
(EMA filter α = 0.18, tilt math, haptic detents) and Pro gating.

## Testing StoreKit 2 locally

The run action of the `TrueAngle` scheme is wired to `Resources/AngleFinder.storekit`
(`storeKitConfiguration` in `project.yml`), so purchases work in the Simulator/device
without App Store Connect:

1. Run the app → Photo tab → measure 3 photos (or tap Settings → *Unlock Pro Forever*).
2. Tap **Unlock Pro Forever — $4.99** → confirm the local StoreKit sheet.
3. Manage/refund/delete transactions in Xcode: **Debug → StoreKit → Manage Transactions…**
   (deleting the transaction re-locks Pro; *Restore Purchase* re-reads entitlements).
4. Test failure paths via **Editor → StoreKit settings** (Ask to Buy, fail transactions).

For TestFlight / production create the Non-Consumable `com.jaekwang.anglefinder.pro`
($4.99, Tier "USD 4.99") in App Store Connect with the same product ID.

## App Review notes (draft)

- Camera usage: live protractor overlay only; frames are never stored or uploaded.
- Photos: picked via `PhotosPicker` (no library permission); saving uses **add-only** access.
- Sample photo: *Photo → Try the Sample Photo* lets reviewers test 3-point measurement
  immediately without granting any permission; it does not consume the free quota.
- IAP: one Non-Consumable, *Restore Purchase* available in the paywall footer and Settings.
- No accounts, no tracking, no network calls.

## Week 2 TODO

- Xcode build + Simulator/device QA (this PR was authored on Linux; core logic is
  unit-tested, the SwiftUI/AVFoundation/StoreKit layer still needs a first Xcode compile).
- App icon artwork (1024 px). Simulator 6.9" screenshots, ASO copy, privacy/support URLs and
  support email (`AppInfo.feedbackEmail` = zerome.dev@gmail.com) are already in place.
- Verify side-tilt sign/direction on device; tune EMA alpha / detent tolerances.
- UI tests for paywall triggers and quota.
