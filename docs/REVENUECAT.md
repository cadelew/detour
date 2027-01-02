# RevenueCat

Debug builds use RevenueCat's **Test Store**: purchases are simulated and nothing is charged. Release builds have billing off.

- iOS install: https://www.revenuecat.com/docs/getting-started/installation/ios
- Configure SDK: https://www.revenuecat.com/docs/getting-started/configuring-sdk
- Identify customers: https://www.revenuecat.com/docs/customers/identifying-customers
- API keys: https://www.revenuecat.com/docs/projects/authentication
- Restore: https://www.revenuecat.com/docs/getting-started/restoring-purchases
- Sandbox / Test Store: https://www.revenuecat.com/docs/test-and-launch/sandbox
- Apple privacy: https://www.revenuecat.com/docs/platform-resources/apple-platform-resources/apple-app-privacy
- Webhooks: https://www.revenuecat.com/docs/integrations/webhooks
- Entitlements: https://www.revenuecat.com/docs/getting-started/entitlements
- Paywalls: https://www.revenuecat.com/docs/tools/paywalls
- Customer Center: https://www.revenuecat.com/docs/tools/customer-center

## How it is wired

| Piece | Where |
|---|---|
| `RevenueCat` and `RevenueCatUI` 5.116.0 (SwiftPM) | `ios/Detour/Billing/project.revenuecat.yml` |
| Enable flag and public key, per configuration | `ios/project.yml` (`configs`) |
| Sign-in, purchases, restore, live customer updates | `ios/Detour/Billing/BillingSession.swift`, `RevenueCatPurchasing.swift` |
| Entitlement check | `BillingSession.shared.hasPro` (`detour_pro`) |
| Paywall (dashboard design, else our own screens) | `ios/Detour/Features/Paywall/` |
| Customer Center and restore | Settings, "Detour Pro" |

- The SDK is configured only with the signed-in Detour user UUID, never anonymously, and `logOut()` is never called.
- Test runs keep billing off, so they create no RevenueCat customers.
- Never put a secret key in the app. A `test_` key must never ship: App Review rejects it. Release needs the Apple `appl_` key.

## Crew limits and the server

The server enforces the limits: free accounts get 1 crew of up to 6, accounts in a crew with a Pro member don't spend that spot, Pro crews hold 12, and nobody is in more than 8. The app only explains them.

- `POST /v1/billing/sync {claimedPro}` -> `{pro}`. The app calls it after sign-in, when Pro changes (purchase, restore, expiry), and on returning to the app. It sends nothing while billing is off or unsettled, so a guess can't remove a membership.
- `REVENUECAT_SECRET_KEY` (server environment only, never in the app): with it the server asks RevenueCat for the subscriber and ignores `claimedPro`. Without it, local and test servers trust `claimedPro`; production ignores it and keeps what is stored.
- A webhook is still needed so renewals and expiry reach the server when the app isn't opened.
- **Release builds have billing off, so a free user there could not upgrade past one crew until it is on.**

## Dashboard

| Item | Identifier | Contents |
|---|---|---|
| Entitlement | `detour_pro` | every product |
| Products | `yearly`, `monthly` | subscriptions |
| Offering (current) | `default` | Annual and Monthly packages |
| Offering (optional) | `welcome` | Annual package with a discounted yearly product |

To use a paywall designed in RevenueCat, publish it on the offering. The app shows it automatically; without one it shows our screens. The 24-hour welcome deal needs the `welcome` offering. Its countdown only appears on our own screens.

Trials and prices come from the products. The Test Store products currently return $79.99 yearly and $9.99 monthly with no trial. The proposal was $29.99 yearly with a 7-day trial, $4.99 monthly, $19.99 welcome year.

Preview the screens with sample prices: Debug launch argument `-DetourPaywallPreview`.

## Before selling

- Make the Pro coats, furniture and den decorations the screens describe. None exist yet.
- Production sign-in. App Store Connect: accept the Paid Apps agreement, create the products, import them into RevenueCat.
- Move the welcome deal's start date to the server, so a reinstall can't restart it.
- Add a privacy policy link to the paywall.
- **Privacy labels.** Update App Store privacy disclosures before shipping RevenueCat: Purchase History is required; User ID applies because Detour uses a custom App User ID; coarse location may apply from IP-derived country. Revisit the nutrition labels if customer attributes or attribution IDs are added later.
- **Server verification.** After purchases exist, the server must treat RevenueCat as a source of subscription events, not the client UI. Register an HTTPS webhook, set the dashboard authorization header, enable HMAC signing, verify `X-RevenueCat-Webhook-Signature` against the raw body, reject stale timestamps, and make handling idempotent by event `id`. After each event, fetch subscriber state with a **secret** server key and store entitlements against the Detour user UUID. The iOS public key cannot grant access by itself.
