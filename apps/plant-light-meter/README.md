# Plant Light Meter scaffold

Open `PlantLightMeter.xcodeproj` on macOS with Xcode and run the `PlantLightMeter` scheme on an iOS 17+ simulator. For a physical device, set your signing team and a unique bundle ID first. For example, to compile without signing:

```sh
xcodebuild -project PlantLightMeter.xcodeproj -scheme PlantLightMeter \
  -configuration Debug -sdk iphonesimulator -derivedDataPath DerivedData \
  CODE_SIGNING_ALLOWED=NO build
```

From this directory, run `swift test` (Swift 5.9+) for the portable conversion tests. The Swift package contains only the math, not the iOS UI.

This build accepts manual lux and shows a daylight-only PPFD estimate. It does not access the camera, make measurements, store history, or take payments. DLI math is covered by the core module but is not shown in the scaffold.

`Plant Light Meter` is an internal display label only. The App Store name is not selected; do not use LeafLux.
