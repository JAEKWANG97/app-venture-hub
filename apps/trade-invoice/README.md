# QuoteRight: Contractor Invoice (trade-invoice)

Estimate → invoice → PDF app for solo tradespeople (plumbers, electricians, handymen, landscapers, cleaners).
Global-first: US English store primary, Korean secondary. One-time Pro purchase ($19.99), no account, no server. Lead message: “Pay once. Your invoices never get locked.”

- Research: [Notion round 3](https://app.notion.com/p/427aa358f1af8108a6a4e7a13d6c63d8) · keyword check: see `appstore/README.md`
- Bundle `com.jaekwang.tradeinvoice` · Pro `com.jaekwang.tradeinvoice.pro` ($19.99 non-consumable) · 5 free documents

## Layout
| Path | What |
|---|---|
| `Sources/Core` | `InvoiceCore`: Decimal money math, totals/tax rules, payments, signatures, revisions, zip backup, tax + trade presets, numbering, quota, library model, CSV, PDF pagination. Foundation only; builds on Linux. |
| `Tests/InvoiceCoreTests` | XCTest for the core (`swift test`, Linux or macOS) |
| `Sources/App` | App entry, `LibraryStore` (JSON + image files in Application Support), StoreKit 2, screenshot mode |
| `Sources/Features` | SwiftUI screens, PDF renderer (`UIGraphicsPDFRenderer`), PDFKit preview, share sheet |
| `Resources` | String Catalogs (en/ko), privacy manifest, StoreKit config, assets |
| `scripts` | localization extract/generate, release metadata checker, screenshot capture |
| `appstore` | App Store Connect text (en-US, ko), privacy policy, support page, review notes |

## Money rules (see `Sources/Core/Totals.swift`)
1. line total = round(qty × unit price) to the currency minor unit (2 for USD, 0 for KRW/JPY)
2. discount (% or fixed) on the subtotal, capped at the subtotal; split between taxable and non-taxable lines pro rata
3. each tax row = round(taxable base × rate), compound rows also include the taxes above them
4. rounding is half away from zero; everything is `Decimal`, stored as strings in JSON

## Build
```sh
swift test                               # core tests (Linux/macOS)
python3 scripts/generate_catalog.py      # after adding UI strings (add the Korean line first)
python3 scripts/check_release_metadata.py
xcodegen generate && open TradeInvoice.xcodeproj
scripts/capture_screenshots.sh out       # 6.9" simulator screenshots, en + ko
```

## Differentiators
- **Pay once. Your invoices never get locked.** Pro is a $19.99 one-time purchase (5 free documents stay).
- **Getting paid:** save Venmo, PayPal.me, Cash App, Zelle, Stripe/Square links, check or other; QR codes on the PDF; deposits and partial payments with balance due; deposits carry over on estimate→invoice.
- **On-site signature:** sign on the phone, print on the PDF, lock amounts, revise to a new numbered copy.
- **Backup:** one zip (JSON + photos + signatures), share sheet or Files, merge or overwrite-with-warning. Linux round-trip tests for the STORE zip.
- **Photo markup (free):** arrows, circles, freehand and text labels, with undo. Original is kept; the marked-up image and caption print on the PDF.
- **Voice line items (free plan, on a document as usual):** on-device `SFSpeechRecognizer` (`requiresOnDeviceRecognition = true`; en-US / ko-KR). The parser lives in `InvoiceCore` and is covered by XCTests. A review sheet is shown before items are added.

## Known limits
- QuoteRight does not process card payments or hold funds; it stores the business's own links and records payments the user enters.
- Remote/e-mail signing is out of scope (on-site signature only).
- No iCloud document sync; move data with Backup & Restore.
- No sync / multi-device; data lives on one iPhone (included in device backups). CSV export is Pro.
- Tax presets are editable starting points (not tax advice); no per-line tax rates, no withholding / reverse-charge.
- No recurring invoices, partial payments/deposits, or e-signature capture (estimates print a signature line).
- No Korean e-tax invoice (전자세금계산서).
- Voice entry requires Apple's on-device speech pack for English or Korean; it will not fall back to a server. Noisy sites and heavy accents need a pass on the review sheet. The parser handles common trade phrasing and Korean amounts such as "백오십만 원", not every dialect or currency format.
- Photo markup is 2D annotation (arrows, circles, freehand, text), not measured dimensions or CAD.
