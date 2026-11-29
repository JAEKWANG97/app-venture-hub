# App Review notes (draft)

- No login. Everything runs on-device; the app makes no network requests (StoreKit only).
- To try it quickly: Documents → **+** → New Estimate → Add from Plumbing Presets → pick a few items → Add. Then tap **Convert to Invoice**, and **Preview & Send PDF** to see the PDF and share sheet.
- Free tier: the first 5 created documents (estimates or invoices). The 6th "New" shows the paywall. Converting an estimate to an invoice never counts. CSV export (Settings → Export CSV) is Pro.
- In-app purchase: non-consumable `com.jaekwang.tradeinvoice.pro` ("QuoteRight Pro", US $9.99). Restore Purchase is in Settings and on the paywall.
- Camera permission is requested only when the user taps Camera in a document's photo section. Library photos use PHPicker (no permission).
- The app does not process payments; invoices only print the user's own payment instructions.

- Photo markup: Documents → open an estimate → add or tap a job-site photo → draw an arrow/circle or add text → Save. The original is kept; the marked-up image and caption appear on the PDF after the totals.
- Add by Voice: in the Items section tap Add by Voice. On a device with on-device speech, speak a phrase and Review Items. In the Simulator, type the example phrase and Review Items (on-device recognition is often unavailable there).
- Camera, microphone and speech-recognition permissions are requested only when the user starts the corresponding feature. Denying them does not block the rest of the app.
