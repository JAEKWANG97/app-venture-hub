# Bundle Counter: App Store Connect submission pack (draft)

Working name in code: **ObjectCounter** (target) / **Bundle Counter** (display name). Copy/paste material for App Store Connect;
limits are enforced by `scripts/check_release_metadata.py` (runs in CI). **Nothing here has been submitted.**

| ASC field | Where | Notes |
|---|---|---|
| Name / Subtitle / Keywords / Promo / Description / What's New | `en-US/*.txt`, `ko/*.txt` | en-US primary, ko localization |
| Category | Primary: **Utilities** · Secondary: **Productivity** | |
| Price | **Free** + non-consumable IAP `com.jaekwang.objectcounter.pro` at **US $7.99** (hypothesis) | |
| Age rating | **4+** | |
| App Privacy | **Data Not Collected** | matches `Resources/PrivacyInfo.xcprivacy` |
| Privacy Policy URL | `*/privacy_url.txt` → `/bundlecounter/privacy/` | draft text: `privacy-policy.md` (page not published yet) |
| Support URL | `*/support_url.txt` → `/bundlecounter/support/` | draft text: `support.md` (page not published yet); email zerome.dev@gmail.com |
| Export compliance | `ITSAppUsesNonExemptEncryption = false` | |
| Review notes | `review-notes.md` | |
| Screenshots | `screenshot-plan.md` | |

## Name options (ASO)
1. **Bundle Counter: Rebar & Pipe** (current draft)
2. **Rebar & Pipe Counter – Tally**
3. **CountSnap: Rebar & Pipe Counter**

## Before submitting
1. Publish the privacy + support pages on GitHub Pages (`gh-pages` branch) at the URLs above.
2. Set `DEVELOPMENT_TEAM`, create the app record + IAP ($7.99), archive with Xcode 26+, TestFlight.
3. Real-device pass with real bundles (rebar, steel pipe, PVC conduit) in daylight and indoor light.
