## Local simulator StoreKit checks

These are local Xcode transactions, not App Store sandbox or real billing. In Xcode choose Edit Scheme > Run > Options > StoreKit Configuration > PlantLightMeter.storekit, then run on an iPhone simulator. Start with cleared test transactions in Debug > StoreKit > Manage Transactions. Do not include the test configuration in the release app resources.

1. New install: manual light measurement works; Pro purchase shows StoreKit's localized price only. Initial entitlement is locked.
2. Choose Buy, then cancel: no entitlement, no history deleted, free measurement continues. Choose Buy and complete: supported presets, projected DLI and history unlock.
3. Quit and relaunch: Pro is still available without account state from the app. Restore Purchases is explicit and returns the same entitlement. With no matching transaction, restore leaves free measurement available.
4. In Xcode's transaction manager, simulate refund/revoke: Pro becomes unavailable without relaunch. App keeps local records; a restored valid entitlement can access them again.
5. Select no configuration for an app build without a configured App Store product, or simulate Load Products error: no purchase can start and no fallback price appears. A verified existing entitlement is independent of product availability; free measurement works.
6. With Ask to Buy enabled, submit purchase: pending status does not unlock. Approving the transaction unlocks via Transaction.updates; declining never does.
7. With product metadata available but verification unavailable/error, purchase/restore must not unlock on an unverified result.

Do not mark the checklist complete without Xcode execution. App Store Connect product setup, sandbox (including restore/refund across devices), and TestFlight are separate.
