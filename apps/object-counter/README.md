# Bundle Counter (working name) — on-device rebar / pipe / conduit counter

Counts round cross-sections in a bundle from one photo, for field material inspection.
iOS 17+, SwiftUI, StoreKit 2 one-time Pro, fully offline (no server, no account).

| | |
|---|---|
| Bundle ID (placeholder) | `com.jaekwang.objectcounter` |
| Pro product | `com.jaekwang.objectcounter.pro` — non-consumable, **$7.99** hypothesis |
| Free tier | 10 saved photo counts, then the paywall. Sample photos never count. Annotated image share is free; CSV export is Pro |
| Support | zerome.dev@gmail.com |

## Layout
```
Sources/Core/        CounterCore (pure Swift, Linux-testable; SwiftPM + Xcode framework target)
  Imaging/           PixelImage (RGBA8), RGB distances, crop / area-average scale / box blur
  Detection/         SampleEstimator, BinaryMask (morphology, components, hole fill, exact EDT),
                     CircleDetector, NonMaxSuppression, CircleFit, ReadingOrder
  Counting/          CountSheet (tap add/remove, uncertain review), PhotoCount, CountSession totals
  Export/            CSVExporter (RFC 4180, CSV-injection guard, ISO-8601 with offset)
  Store/             CountQuota (10 free), ProFeature, PaywallPolicy
  Synthetic/         Deterministic bundle generator (solid/hollow, hex/square, noise, lighting) + accuracy metric
Sources/App/         App entry, StoreManager (StoreKit 2), SessionStore, ScreenshotMode (Debug only)
Sources/Features/    Home (session), Count (area → sample tap → review), Vision proposer, renderer, Paywall, Settings
Tests/CounterCoreTests  XCTest (also run by `swift test` on Linux/CI)
scripts/             capture_screenshots.sh, check_release_metadata.py, generate_catalog.py, extract_strings.py
appstore/            en-US + ko metadata, privacy/support drafts, review notes, screenshot plan
```

## Build
```
swift test                      # core + accuracy tests (macOS or Linux)
xcodegen generate && open ObjectCounter.xcodeproj
scripts/capture_screenshots.sh  # 1320×2868 en + ko demo scenes
python3 scripts/check_release_metadata.py
```

## Detection approach (all on-device)
1. **Area (ROI)**: the user frames one bundle; everything outside is ignored.
2. **Sample**: the user taps one typical end and picks **Solid** (rebar) or **Hollow** (pipe/conduit).
   32 rays are cast from the tap on a denoised window; the median distance to the first colour edge
   (solid) or the second edge (hollow: bore → wall → outside) gives the radius, and the median colour
   of the disc / wall ring gives the reference colour and its spread.
3. **Working scale**: the crop is downscaled so the sample radius is ~16 px (hollow: wall ≥ 5 px), max side 1600, then 3×3 box-blurred.
4. **Mask**: pixels within a shade-tolerant colour distance of the sample (brightness matched within ×0.75–1.33,
   so uneven light and bevels still match). Tolerance = clamp(1.6 × spread + 30, 35…140) × sensitivity factor.
   Solid: morphological opening. Hollow: closing, then bores are filled only if they look like bores
   (area 0.25–2.2× the sample bore, extent ≥ 0.55, aspect 0.5–2), so gaps between pipes stay open.
5. **Centres**: exact Euclidean distance transform; local maxima (window 0.4 r, peak ≥ 0.55 r) are item
   centres. This splits touching items as long as a thin gap or shadow line separates them.
6. **Apple Vision**: `VNDetectContoursRequest` contours that fit a circle (roundness ≥ 0.85, radius 0.45–1.5×)
   are added as extra candidates.
7. **Score** = 0.45 size agreement + 0.35 mask fill + 0.2 colour match; non-max suppression at 1.15 r;
   drop < 0.5; flag **uncertain** (orange) if score < 0.72, size off by > ±28 %, or centre on the area edge.
8. **Review**: numbered dots in reading order; tap a dot to remove, tap empty space to add; session total across photos.

## Accuracy (synthetic, `swift test`)
Dense hex and square bundles, 15–121 items, solid and hollow, sensor noise up to σ 18, 30 % light fall-off,
touching items with zero extra gap, ±12 % diameter variation, radius down to 5 px, large photos (downscaled):
**100 % recall and precision** on all accuracy cases (thresholds in tests are ≥ 97 %, ≥ 93–95 % for the noisiest).
Different-colour and ~2× different-size items next to the bundle are rejected.

## Known limits
- Needs a visible gap, shadow or colour edge between neighbouring items; perfectly fused ends merge.
- Background the same colour as the items (e.g. rusty bars on rusty ground) creates false dots → frame tightly.
- Strong perspective (ends look like ovals), heavy glare / specular highlights, paint marks.
- Mixed sizes beyond ~±30 % of the tapped item are skipped (count each size separately).
- Items cut by the area edge are flagged uncertain, not resolved.
- Synthetic tests are not real photos; real-device validation with field photos is still needed.
- Out of scope: board-feet, LiDAR, live video counting, model training, stacked boxes, team/cloud.
