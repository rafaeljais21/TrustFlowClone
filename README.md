# TrustFlow

AI-assisted ordering, e-invoice and payment-verification app for vendors, SMEs
and customers. Pilot: Kedai Cetak Maju, a printing shop in Parit Raja.

BIC32203 Mobile Application Development, Group 15, UTHM, 2026/2027.

## Run

```
flutter pub get
flutter run
```

The app connects to the Supabase project in `lib/config.dart`.

### Pilot accounts

Password for all three: `TrustFlow2026!` (change these before showing the app
to anyone outside the team).

| Role | Email |
| --- | --- |
| Customer | harrish@example.com |
| Shop owner | owner@trustflow.test |
| Vendor | vendor@papersupplies.test |

Picking a role on the login screen fills in its email. New users can also sign
up with "Create account". Only emails listed in `owner_emails` can become an
owner; anyone else who asks for the owner role becomes a customer.

## Backend (Supabase)

| Proposal | Supabase |
| --- | --- |
| Role-based login | Supabase Auth, role kept in `profiles` |
| Cloud database | Postgres tables: products, orders, incidents, receipt_refs, vendor_accounts, deliveries, vendor_invoices |
| Live order tracking | Realtime: the customer's tracker updates when the owner moves an order |
| Security | Row Level Security on every table, server-side order functions |

Security rules, in short:

- Customers see only their own orders; the owner sees all orders.
- Orders are created and changed only through database functions
  (`place_order`, `approve_artwork`, `advance_order`, `mark_order_paid`, ...).
  They price orders from the products table and check the caller's role, so the
  app cannot set its own price, stage or role.
- Incidents and seen receipt references are visible only to the owner.
- Vendors see only their own deliveries and invoices. A change of bank details
  waits for the owner to confirm it.

SQL is in `supabase/`:

- `migrations/001_schema.sql` tables, sign-up trigger
- `migrations/002_security.sql` Row Level Security and server functions
- `migrations/003_private_helpers.sql`, `004_use_private_helpers.sql` role helpers moved out of the public API
- `migrations/005_advance_from_stage.sql` stops a double tap from skipping a stage
- `migrations/006_handover_needs_payment.sql` refuses handover before payment is confirmed
- `migrations/007_server_trusts_no_client_payment.sql` stops clients from self-marking orders paid
- `migrations/008_paypal_checkout_and_subscriptions.sql` PayPal server sessions, `place_paid_order`, and server-controlled Shop Pro subscriptions
- `functions/paypal-checkout`, `functions/paypal-subscription`, `functions/paypal-return` Supabase Edge Functions for PayPal Sandbox Orders v2 and Subscriptions v1
- `seed.sql` pilot accounts and demo data

To set up a new project, run the migrations in order in the Supabase SQL editor,
then `seed.sql`, set `PAYPAL_CLIENT_ID` and `PAYPAL_CLIENT_SECRET` in Supabase
Edge Function secrets, deploy the three PayPal Edge Functions, and put the new
URL and publishable key in `lib/config.dart`.

## Screens

| No. | Screen | Role | File |
| --- | --- | --- | --- |
| 1 | Splash and login | All | `lib/screens/login.dart` |
| 2 | Orders and tracking | All | `lib/screens/orders.dart` |
| 3 | Quotation, e-invoice, e-receipt | All | `lib/screens/documents.dart` |
| 4 | Catalog and quote with AI order intake | Customer | `lib/screens/quote.dart` |
| 5 | Cart and checkout (PayPal sandbox) | Customer | `lib/screens/checkout.dart` |
| 6 | Delivery and pickup map | Customer | `lib/screens/map.dart` |
| 7 | Verify shop by QR | Customer | `lib/screens/verify_shop.dart` |
| 8 | Dashboard with incidents | Owner | `lib/screens/dashboard.dart` |
| 9 | AI receipt and QR check | Owner | `lib/screens/ai_check.dart` |
| 10 | Products and low stock | Owner | `lib/screens/products.dart` |
| 11 | Vendor portal | Vendor | `lib/screens/vendor.dart` |
| 12 | Profile, settings and plans | All | `lib/screens/profile.dart` |

Wide screens (landscape, tablet) switch from the bottom navigation bar to a
navigation rail (`lib/screens/shell.dart`).

## Code structure

- `lib/data/repository.dart` interfaces for sign-in and shop data
- `lib/data/supabase_repository.dart` the Supabase implementation
- `lib/data/memory_repository.dart` in-memory implementation with the same rules, used by the tests
- `lib/state/` Bloc cubits for the session and the live shop data
- `lib/services.dart` payment and AI checks behind interfaces
- `lib/pdf_documents.dart` PDF quotation, e-invoice and e-receipt with a verification QR

## Status

Working:
- Supabase sign-in, sign-up, roles and saved sessions
- Orders, products, incidents and vendor data stored in Supabase with live updates
- Rules-based receipt check, QR Guard and AI order intake
- PDF export and sharing with scannable verification QR codes
- English/BM, large text, high contrast, dark mode, portrait and landscape
- Camera QR scanning, reading receipt photos on the phone, fingerprint lock
- Accessibility: screen reader labels and announcements, 48dp touch targets,
  reduced motion, checked by `test/accessibility_test.dart`
- OpenStreetMap view, address search (Nominatim), location permission and
  distance to the shop (`lib/location.dart`; the shop pin is approximate)
- MyInvois-layout JSON export of the e-invoice, general-public (consolidated)
  format. Not submitted to or validated by LHDN; the shop's tax numbers in
  `lib/myinvois.dart` are placeholders
- PayPal Sandbox checkout (Orders API v2) and Shop Pro recurring subscription
  (Subscriptions API v1) via Supabase Edge Functions (`paypal-checkout`,
  `paypal-subscription`, `paypal-return`). Pass `--dart-define=USE_MOCK_PAYPAL=true`
  to test without deployed Edge Functions.

Not connected yet:
- Language-model explanation for the receipt check (Edge Function)
- Hive offline cache
- Saving the delivery address with the order

## Tests

```
flutter test
```

The tests use the in-memory repository, so they need no network. They open
every screen at four screen sizes, with normal and large text and in dark mode,
and run the main flows, including the server rules (stale stage updates refused,
sign-up cannot grant the owner role).
