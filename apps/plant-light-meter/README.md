# SproutGauge: Grow Light Meter

Open `PlantLightMeter.xcodeproj` in Xcode and select the shared `PlantLightMeter` scheme. A physical device still needs an eligible signing team. The iOS display name and en-US storefront title are **SproutGauge: Grow Light Meter**. App Store Connect name availability and trademark clearance are pending. Do not use the competing name Leaflux.

**Release IDs (confirmed):** Bundle `com.jaekwang.plantlightmeter`; non-consumable Pro `com.jaekwang.plantlightmeter.pro`. App Store Connect registration remains pending.

From this directory run the portable domain tests, then the same core XCTest cases on an iOS 17+ simulator:

```sh
swift test
xcodebuild test -project PlantLightMeter.xcodeproj -scheme PlantLightMeter \
  -destination 'platform=iOS Simulator,id=<SIMULATOR_UDID>' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

Both app and XCTest link the local `LightMeterCore` Swift package. The app uses a committed Xcode project so no generation step is needed.

- Manual lux: estimated PPFD using disclosed single-source example presets. Unknown, mixed, modern LED and specialty lights do not produce PPFD.
- Projected DLI: enter 0–24 hours. DLI assumes constant light, not an integrated real-world daily reading.
- Camera: rear wide-angle, relative comparison only after stable samples. No absolute values or shipped calibration profiles, no saved frames. Without a supported camera or permission, use manual entry.
- Local history: Pro can save and label manual readings as immutable JSON snapshots. Saved readings remain readable and erasable after entitlement loss. Camera comparisons are session-only and are not saved: the unitless ratio is only valid against a baseline made with the same light source, device, diffuser and angle. Leaving the session clears the baseline; no uncalibrated camera values enter physical-unit history.
- Pro: verified StoreKit 2 non-consumable unlocks additional supported presets, projected DLI and saving history; no backend or subscription. Free manual daylight and relative camera modes are not blocked. The local StoreKit configuration is for development only. See [test runbook](appstore/StoreKit-checklist.md).
- Settings → Contact support opens a pre-addressed email to `zerome.dev@gmail.com` without attaching readings or sending anything automatically. See the [submission pack](appstore/README.md) for the public privacy and support URLs.
- Before release: check the bundled privacy manifest, verify the public links from a signed-out browser, run StoreKit transaction QA, validate the physical camera against reference meters, and verify storefront name availability and trademarks. Simulator tests do not establish camera accuracy or App Store purchase behavior.

Run `python3 scripts/check_release_metadata.py` for offline metadata/config validation. CI also checks the simulator app bundle. See the [draft submission pack](appstore/README.md) for metadata, screenshot specs, and outstanding release gates.
