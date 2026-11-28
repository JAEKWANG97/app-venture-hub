# en-US App Store screenshot plan

**Target:** 6.9-inch iPhone slot, portrait, **1320 × 2868 px** (width × height). Capture on a compatible Pro Max simulator or device at native size. Export opaque PNG (JPEG also accepted). Keep captions inside the canvas and readable at storefront scale. Check the required slots shown by App Store Connect before upload; if the medium Dynamic Island slot is also required, capture separately at an accepted native size rather than stretching a large image. [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)

| Order | Actual screen to capture | English caption |
| --- | --- | --- |
| 1 | Free manual input: daylight selected; use the app's labeled 10,000 lux sample and visible estimated PPFD result. Do not crop the sample label. | Estimate PPFD from a lux reading |
| 2 | Pro-enabled DLI: manually enter 5400 lux, daylight and 12 hours. Keep the 4.32 result, hour input and “assumes constant light” qualifier visible. | Project daily light from your schedule |
| 3 | Pro history: save a separate manually entered test reading with a fictional label, then open Saved Readings and keep the timestamp and manual data type visible. | Keep manual readings on your device |

Capture the actual app screens; set up test Pro using the local StoreKit configuration rather than simulating the UI in artwork. Do not use real user records. Use an external caption if needed, but never draw results the app did not produce. No camera screenshot in this pack: relative mode must be verified on a physical device first, and uncalibrated camera data must never be presented as measured lux, PPFD or DLI. The plan is not a set of captured images.
