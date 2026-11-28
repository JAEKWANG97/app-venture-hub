# Screenshot plan (6.9" iPhone, 1320x2868; reuse for 6.5" if required)

Capture real, working flows only (no mock UI). Use the Simulator for the sample-photo, level,
paywall, onboarding, and the camera-HUD demo (`-screenshotScene camera`: sample viewfinder +
fixed tilt, since the Simulator has no camera or CoreMotion). A live-camera shot from a real
iPhone can replace the demo frame for submission if desired.
Each caption is a headline overlay; keep ko and en sets in the same order.

| # | Screen | en caption | ko caption | Source |
|---|---|---|---|---|
| 1 | Live camera with centered level crosshair and protractor overlay | Measure any angle with your camera | 카메라로 어떤 각도든 측정 | Simulator demo (`02-camera-level`); real device preferred for the store |
| 2 | Photo tab, 3 points placed, angle badge, loupe visible | Measure from any photo | 사진으로도 바로 측정 | Simulator (sample photo) |
| 3 | Level tab, bubble centered, tilt readout | Built-in bubble level | 내장 기포 수평계 | real device (sensors) |
| 4 | Zero Calibration / unit picker (rad, % slope) | Calibrate to any surface | 원하는 면을 0°로 보정 | real device |
| 5 | Paywall sheet showing "One-time · No Subscription · 100% Offline" and $4.99 | Pay once. No subscription. | 한 번만 결제, 구독 없음 | Simulator (.storekit) |
| 6 | Annotated export result | Save and share clean images | 깔끔한 이미지로 저장·공유 | Simulator (sample photo) |

Rules: no competitor names, no accuracy numbers, no price other than the StoreKit-displayed one,
status bar 9:41 full battery. Generate with Xcode Simulator "iPhone 17 Pro Max" (or the current 6.9" device).
