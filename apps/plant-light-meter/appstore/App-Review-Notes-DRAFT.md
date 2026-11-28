# Draft App Review notes — do not submit yet

1. Open the app. In **Manual input**, tap **Try sample input (10,000 lux)**. The number is an explicitly labeled sample, not a measurement. Daylight defaults to approximately 185.2 µmol/m²/s estimated PPFD. Change the source to **Unknown, mixed, LED or specialty** to see that no PPFD is inferred.
2. On a physical test device, **Camera comparison** first explains the paper diffuser and in-memory frame processing. Choose **Continue to camera** to request permission. Denying permission or having no supported rear camera leaves manual input available. No camera calibration profiles ship in this build; it reports only a relative comparison, never absolute lux, PPFD or DLI.
3. For a configured and verified Pro entitlement, try 5,400 lux, daylight, and 12 hours → 4.32 projected DLI. Enter your own lux (rather than the sample), optionally label a position, save it and open History. Delete all readings through the confirmation dialog.
4. Pro is a non-consumable IAP (`com.jaekwang.plantlightmeter.pro`). The app displays the store-provided local price. **Restore Purchases** is available under **Pro**. A missing product does not block free manual daylight estimation.

Release gate: finish physical validation and Xcode StoreKit / Sandbox / TestFlight testing; provide review screenshots and public privacy-policy URL; do not submit unavailable products, unverified camera claims, or placeholders.
