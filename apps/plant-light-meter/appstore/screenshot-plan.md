# App Store simulator screenshots (en-US and ko)

**Target:** 6.9-inch iPhone slot, portrait, **1320 × 2868 px** (width × height). Capture on a compatible Pro Max simulator or device at native size. Export opaque PNG (JPEG also accepted). Keep captions inside the canvas and readable at storefront scale. Check the required slots shown by App Store Connect before upload; if the medium Dynamic Island slot is also required, capture separately at an accepted native size rather than stretching a large image. [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)

| Order | Actual screen to capture | English caption |
| --- | --- | --- |
| 1 | Free manual input: daylight selected, fictional 10,000 lux and a large estimated PPFD result card. | Estimate PPFD from a lux reading |
| 2 | Pro-enabled DLI: manually enter 5400 lux, daylight and 12 hours. Keep the 4.32 result, hour input and “assumes constant light” qualifier visible. No unrelated sample button; keep the Pro purchase badge visible. | Project daily light from your schedule |
| 3 | Pro history: open Saved Readings with fictional manual records and keep the timestamp, manual data type, and Pro requirement for saving visible. | Keep manual readings on your device |
| 4 | SproutGauge Pro: show the three feature rows and Restore Purchases. The Debug purchase is a no-op; show the fixed US $6.99 fallback (explicitly USD in Korean). The production button shows the StoreKit storefront price. | Unlock Pro with a one-time purchase |

Run `scripts/capture_screenshots.sh` on macOS with Xcode from this app directory. Locally it creates a disposable 6.9-inch simulator; on GitHub it can reuse a runner-provided 6.9-inch device. It installs the Debug app and captures actual simulator frames into `appstore/screenshots/{en-US,ko}/`. It checks each frame's dimensions, language and scene. GitHub Actions retains the same capture as a downloadable artifact.

The Debug-only launch argument `-screenshotScene measurement|dli|history|paywall` selects a representative screen. Manual values and fictional history are deterministic, are not persisted, and do not open the camera or use StoreKit. Coefficient explanation and source remain available in the real app, but are omitted from capture scenes. “Presets” here means the currently shipped light-source presets, not recommendations for individual plants. Korean captures localize the captured UI, not the entire Korean storefront or app. For IAP review, separately capture the configured StoreKit product and verified local price; the demo image does not prove transactions. No camera image is included until physical validation.
