# RevenueCat readiness

Detour is prepared for RevenueCat. Billing stays **disabled by default**. This slice does not show paywalls, start purchases, gate existing features, or invent App Store products.

Official references used for this prep:

- iOS install: https://www.revenuecat.com/docs/getting-started/installation/ios
- Configure SDK: https://www.revenuecat.com/docs/getting-started/configuring-sdk
- Identify customers: https://www.revenuecat.com/docs/customers/identifying-customers
- API keys: https://www.revenuecat.com/docs/projects/authentication
- Restore: https://www.revenuecat.com/docs/getting-started/restoring-purchases
- Sandbox / Test Store: https://www.revenuecat.com/docs/test-and-launch/sandbox
- Apple privacy: https://www.revenuecat.com/docs/platform-resources/apple-platform-resources/apple-app-privacy
- Webhooks: https://www.revenuecat.com/docs/integrations/webhooks
- Entitlements: https://www.revenuecat.com/docs/getting-started/entitlements

Pinned SDK: official SwiftPM package `https://github.com/RevenueCat/purchases-ios-spm.git` at exact version **5.115.1**. Product: `RevenueCat` only. `RevenueCatUI` is omitted until a later paywall task. CocoaPods is not used.

## Current behavior

- `BillingSession.shared` loads config from environment or Info.plist and stays disabled unless both are present:
  - enable flag `DETOUR_REVENUECAT_ENABLED` / `DetourRevenueCatEnabled` is `1`, `true`, or `yes`
  - public SDK key `REVENUECAT_PUBLIC_API_KEY` / `RevenueCatPublicAPIKey` starts with `appl_` or `test_`
- Secret keys (`sk_`, `dk_`), empty values, and unresolved `$(BUILD_SETTING)` placeholders are rejected.
- No API key is hardcoded.
- If the RevenueCat module is not linked, `#if canImport(RevenueCat)` falls back to a no-op client. Default offline builds do not fetch the package.
- The SDK is configured only after an authenticated Detour user UUID is set. The adapter never configures anonymously and never calls `Purchases.logOut()`, because RevenueCat logout creates a new `$RCAnonymousID`.
- Logout and account switch clear local billing status immediately. In-flight identify/restore results from a previous user are ignored.
- Restore and status refresh exist as future seams. They do nothing while disabled or signed out. Restore can show an Apple ID prompt, so a later UI task must call it only from a user action.
- Existing Detour features are not gated.

## Host integration seam

`BillingSession` is `@MainActor`. The host should call this synchronously whenever identity changes, including logout. Async RevenueCat work stays inside the session.

```swift
BillingSession.shared.setUser(app.userId) // authenticated Detour UUID
BillingSession.shared.setUser(nil)        // logout, deletion, unauthorized, or switch cleanup
```

Pass only the stable Detour user UUID from `/me`. Do not pass persona names, emails, device IDs, or empty strings. Invalid values are treated as signed out.

Later optional reads, still unused by current UI:

```swift
let status = BillingSession.shared.status
await BillingSession.shared.refreshStatus()
await BillingSession.shared.restorePurchases()
```

`status.activeEntitlementIDs` stays empty until real entitlements exist in the RevenueCat dashboard. Do not hardcode product or entitlement identifiers in the app before those dashboard records exist.

Call `setUser` from the host after login, session restore, sign-out, account deletion, and unauthorized handling. This prep does not edit `AppModel`.

## Local wiring

Default generate remains package-free:

```bash
cd ios
xcodegen generate
```

To link the pinned SDK later, without changing other project settings:

```bash
cd ios
DETOUR_ENABLE_REVENUECAT=1 xcodegen generate
```

That generate includes `ios/Detour/Billing/project.revenuecat.yml`, which adds `purchases-ios-spm` 5.115.1 to the Detour target. Leave this overlay off for ordinary offline/default builds.

Runtime enablement still needs a public key and the enable flag. XcodeGen writes these optional Info.plist keys from `ios/project.yml`:

- `DetourRevenueCatEnabled` = `$(DETOUR_REVENUECAT_ENABLED)` with build-setting default `NO`
- `RevenueCatPublicAPIKey` = `$(REVENUECAT_PUBLIC_API_KEY)` with build-setting default empty

Override those build settings to enable a later build. Do not hardcode a key in source. Simulator Debug can also use scheme environment variables `DETOUR_REVENUECAT_ENABLED` and `REVENUECAT_PUBLIC_API_KEY`.

Use the **public** iOS SDK key from the RevenueCat dashboard. Never put a secret REST key in the app, repo, or CI logs.

Do not add the In-App Purchase capability or change signing in this prep. Add that later with a real Apple team, after products exist.

## Remaining external work

These steps are intentionally unfinished. No RevenueCat project, App Store Connect products, sandbox testers, or webhook endpoint were created here.

1. **Dashboard.** Create a RevenueCat project and iOS app for bundle ID `app.detour.ios`. Copy the public Apple SDK key. Create entitlements and offerings only after product decisions exist.
2. **App Store Connect.** Accept the Paid Apps agreement. Create the real products in App Store Connect, then import those exact product IDs into RevenueCat. This document does not invent product IDs, prices, or entitlement names.
3. **Sandbox.** Start with RevenueCat Test Store using a `test_` key if needed. Before release, switch to the Apple public `appl_` key and test with Apple sandbox / TestFlight. Never submit a Test Store key in a Release build.
4. **Privacy.** Update App Store privacy disclosures before shipping RevenueCat: Purchase History is required; User ID applies because Detour uses a custom App User ID; coarse location may apply from IP-derived country. Revisit the nutrition labels if customer attributes or attribution IDs are added later.
5. **Authenticated webhook and entitlement verification.** After purchases exist, the server must treat RevenueCat as a source of subscription events, not the client UI. Register an HTTPS webhook, set the dashboard authorization header, enable HMAC signing, verify `X-RevenueCat-Webhook-Signature` against the raw body, reject stale timestamps, and make handling idempotent by event `id`. After each event, fetch subscriber state with a **secret** server key and store entitlements against the Detour user UUID. The iOS public key cannot grant access by itself.
6. **Host wiring.** After the next project generation, call `BillingSession.shared.setUser` from identity changes. Only then consider restore UI, paywalls, or feature gates. Info.plist RevenueCat keys are declared in XcodeGen `info.properties` and stay disabled until build settings are overridden.

## Verification notes

Billing unit tests use `MockPurchasing` and do not contact RevenueCat, StoreKit, or App Store Connect. Default app builds should keep working if the package cannot be fetched, because the overlay is opt-in and the adapter compiles without `RevenueCat`.
