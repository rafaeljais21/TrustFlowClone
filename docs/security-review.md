# TrustFlow security review

Date: 3 December 2026. Scope: Flutter app (`lib/`), Android build settings,
Supabase database (tables, row-level security, functions), and all 118
third-party packages.

## How it was checked

| Check | Tool | Result |
|---|---|---|
| Known vulnerabilities in packages | OSV database (osv.dev), all 118 pub.dev packages in `pubspec.lock` | None found |
| Database security lints | Supabase security advisor | See "Accepted" below |
| Who can read and change each table | SQL on `pg_policies` and column grants | Row-level security on every table; writes only through checked functions |
| Database functions | Read every `SECURITY DEFINER` function | Each one checks the caller's identity or owner role |
| Secrets in the code | Search of all tracked files | No private keys; only the Supabase publishable key, which is meant to ship in apps |
| Android settings | `AndroidManifest.xml`, `build.gradle.kts` | Two fixes, one open item |
| Automated tests | `flutter test` | 219 passing |

## Found and fixed

| # | Problem | Risk | Fix |
|---|---|---|---|
| 1 | `place_order` marked an order **paid** whenever the phone sent any payment reference. Calling the API directly with a made-up reference skipped payment. | High: breaks the app's main promise | Migration 007: an online payment is only *reported*. The order stays unpaid until the owner confirms it in their PayPal account (`mark_order_paid` is owner-only). The Trust Trail shows "Payment sent · shop confirming". |
| 2 | Any signed-in user could file a receipt incident on **any** order, which flags its payment and blocks its handover. | Medium: lets one customer hold up another's order | Migration 007: customers may only report QR problems, and only on their own orders or none. |
| 3 | The e-receipt QR was plain text that nothing checked, so a printed copy could be edited or invented. | Medium | Staff now scan e-receipts in **Check → Check a customer's e-receipt**. The QR only says which order to look up; the live order decides. Changed or invented receipts are saved as incidents. |
| 4 | Android could back up the app's data, including the sign-in session. | Medium | `android:allowBackup="false"`. |
| 5 | The sign-in session was stored in plain app preferences. | Medium | Now stored in the Android Keystore through `flutter_secure_storage` (`lib/data/secure_session_storage.dart`). |
| 6 | Order sizes had no upper bound. | Low | `place_order` caps cart size (50 lines) and quantity (100,000). |
| 7 | Users could set `profiles.plan = 'pro'` directly from the phone, and online PayPal payments needed manual confirmation. | Medium | Migration 008 + Supabase Edge Functions (`paypal-checkout`, `paypal-subscription`): revokes client `UPDATE (plan)` on `profiles`, verifies PayPal subscriptions server-side, prices carts server-side, captures PayPal Sandbox orders server-side, and marks orders paid through a `service_role`-only `place_paid_order` RPC. |

## Already in place (verified)

- Row-level security on all nine tables; the `anon` role has no access at all.
- Customers see only their own orders; vendors only their own invoices and deliveries.
- Users can change only their name and plan, never their role. The owner role is granted only to emails on the server's `owner_emails` list.
- Every change to an order goes through a function that checks who is calling, refuses stale updates, and refuses handover before payment (migration 006).
- Receipt images are read on the phone and deleted straight after (PDPA).
- Fingerprint/PIN lock, HTTPS only, no logging of personal data.

## Accepted (by design)

- **"SECURITY DEFINER function callable by signed-in users"** (8 warnings): intended. These functions are the only way to write data, and each checks the caller (`auth.uid()` or owner role) before doing anything.
- **`owner_emails` has row-level security but no policies**: intended. No app user may read or change it.

## Still open: needs your action

| Item | Why it matters | What to do |
|---|---|---|
| Release APK is signed with the debug key | Anyone could build an "update" signed the same way | Create your own upload keystore before giving the APK to real users, and keep its password private |
| PayPal Edge Functions require deployment & secrets | Sandbox checkout and subscriptions need `PAYPAL_CLIENT_ID` and `PAYPAL_CLIENT_SECRET` on the server | Run migration `008_paypal_checkout_and_subscriptions.sql`, set Supabase Secrets, and deploy `paypal-checkout`, `paypal-subscription`, and `paypal-return` |
| Leaked-password protection is off | Users could pick a password known from breaches | Supabase dashboard → Authentication → enable leaked password protection (may need a paid Supabase plan) |
| Demo password `TrustFlow2026!` is in the code and seed data | Fine for a demo, unsafe for real users | Keep the GitHub repository private; change the passwords before any real pilot |
