# Plant Light Meter

Open `PlantLightMeter.xcodeproj` in Xcode and select the shared `PlantLightMeter` scheme. The bundle ID is `com.jaekwang.plantlightmeter`; a physical device still needs an eligible signing team. `Plant Light Meter` is an internal display label only. The App Store name is not selected; do not use LeafLux.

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
- Local history / purchases: not included at this checkpoint.
