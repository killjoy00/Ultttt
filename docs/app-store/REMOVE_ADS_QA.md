# iOS Remove Ads — release acceptance

The next 1.0.1 TestFlight build enables the existing non-consumable `com.killjoy00.ultttt.remove_ads`. US price is $1.99 (store-localized display price; no hard-coded production price), no subscription, all game modes free. Android and backend are unchanged. Use the existing App Store Connect product, not a duplicate. A local StoreKit configuration is a **test fixture only**, not evidence of live product availability or App Review approval.

## Automated
- iPhone simulator: existing gameplay/Focus tests plus a separate hosted StoreKitTest run with the local product. Check initial no-banner-before-entitlement state, exact SKU/type/price, verified purchase, ownership from a fresh manager, explicit restore, duplicate purchase guard, refund and re-eligibility.
- Keep actual XCResult. No store credentials, real charges or live ad clicks.

## Before public submission
- Verify existing product in App Store Connect, non-consumable type, approved US $1.99 price, territory availability, localization, review screenshot, and product status.
- Test signed TestFlight with a real sandbox tester: fresh non-owner, price lookup, cancellation, successful purchase, no banner across relaunch/foreground, restore on another device/account as appropriate, unavailable product, pending approval and refund/revocation. Register AdMob test devices; don't click live ads. Confirm More-menu advertising privacy options remain independent of the purchase.
- Ensure Apple privacy nutrition labels and required UMP consent coverage are accurate; review the updated store text.
- First IAP must accompany the new app version in App Review. Select the exact newly tested build and existing IAP. No automatic submission or public rollout without owner authorization. TestFlight upload alone is not approval.
