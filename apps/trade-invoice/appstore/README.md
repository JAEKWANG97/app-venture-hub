# QuoteRight: App Store Connect submission pack (draft)

Code name **TradeInvoice** (Xcode target) / display name **QuoteRight**. Copy/paste material for App Store Connect;
limits are enforced by `scripts/check_release_metadata.py` (runs in CI). **Nothing here has been submitted.**

| ASC field | Where | Notes |
|---|---|---|
| Name / Subtitle / Keywords / Promo / Description / What's New | `en-US/*.txt`, `ko/*.txt` | en-US primary, ko localization |
| Category | Primary: **Business** · Secondary: **Productivity** | |
| Price | **Free** + non-consumable IAP `com.jaekwang.tradeinvoice.pro` at **US $19.99** | 5 free documents |
| Age rating | **4+** | |
| App Privacy | **Data Not Collected** | matches `Resources/PrivacyInfo.xcprivacy` |
| Privacy Policy URL | `*/privacy_url.txt` → `/quoteright/privacy/` | draft text: `privacy-policy.md` (page not published yet) |
| Support URL | `*/support_url.txt` → `/quoteright/support/` | draft text: `support.md` (page not published yet); email zerome.dev@gmail.com |
| Export compliance | `ITSAppUsesNonExemptEncryption = false` | |
| Review notes | `review-notes.md` | |
| Screenshots | `screenshot-plan.md` | |

## Name (from the 2026-11-29 US keyword check)
- **QuoteRight: Contractor Invoice** (30/30) + subtitle **Handyman Estimate Maker & PDF** (29/30)
- Trade keywords (handyman / plumber / landscaping / cleaning invoice) rank apps with 0–13 ratings in the top 3, so title words matter most. "contractor estimate & invoice" and "estimate maker for contractors" are first-level autocomplete hints with mid-size incumbents.
- Bundle id is brand-neutral (`com.jaekwang.tradeinvoice`) so the store name can change.

## Differentiators (v1.1 of the MVP)
- Photo markup is **free**. Voice entry is included on the free plan; items are saved on a document (the 5-document quota applies as usual). Both run fully on-device.
- Keyword check notes: `/workspace/venture-hub-notes/invoice/keyword-check.md`. "voice", "dictate", "markup", "annotate", "photo" added to the US keyword field; title still carries Contractor + Invoice.

## Before submitting
1. ASA keyword popularity check once the developer account is approved (kill criterion: fewer than 5 of 10 trade keywords at popularity ≥ 20 → rethink).
2. Publish the privacy + support pages on GitHub Pages (`gh-pages` branch) at the URLs above.
3. Set `DEVELOPMENT_TEAM`, create the app record + IAP ($19.99), archive with Xcode 26+, TestFlight.
4. Real-device pass: camera photo, share to Mail/Messages, print a Letter + A4 PDF, long invoice (30+ lines) pagination.
