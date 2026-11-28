# App Store simulator screenshots (en-US and ko)

**Target:** 6.9-inch iPhone slot, portrait, **1320 × 2868 px** (width × height). Capture on a compatible Pro Max simulator or device at native size. Export opaque PNG (JPEG also accepted). Keep captions inside the canvas and readable at storefront scale. Check the required slots shown by App Store Connect before upload; if the medium Dynamic Island slot is also required, capture separately at an accepted native size rather than stretching a large image. [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)

| Order | Actual screen to capture | English caption |
| --- | --- | --- |
| 1 | Free manual input: daylight selected; use the app's labeled 10,000 lux sample and visible estimated PPFD result. Do not crop the sample label. | Estimate PPFD from a lux reading |
| 2 | Pro-enabled DLI: manually enter 5400 lux, daylight and 12 hours. Keep the 4.32 result, hour input and “assumes constant light” qualifier visible. | Project daily light from your schedule |
| 3 | Pro history: open Saved Readings with fictional manual records and keep the timestamp and manual data type visible. | Keep manual readings on your device |
| 4 | Pro offer: show the actual offer copy and Restore Purchases. The visible US price is an example and the Debug purchase is a no-op. | Unlock Pro with a one-time purchase |

Run `scripts/capture_screenshots.sh` on macOS with Xcode from this app directory. Locally it creates a disposable 6.9-inch simulator; on GitHub it can reuse a runner-provided 6.9-inch device. It installs the Debug app and captures actual simulator frames into `appstore/screenshots/{en-US,ko}/`. It checks each frame's dimensions, language and scene. GitHub Actions retains the same capture as a downloadable artifact.

The Debug-only launch argument `-screenshotScene measurement|dli|history|paywall` selects a representative screen. Manual values and fictional history are deterministic, are not persisted, and do not open the camera or use StoreKit. “Presets” here means the currently shipped light-source presets, not recommendations for individual plants. Korean captures localize the captured UI, not the entire Korean storefront or app. For IAP review, separately capture the configured StoreKit product and verified local price; the demo image does not prove transactions. No camera image is included until physical validation.
