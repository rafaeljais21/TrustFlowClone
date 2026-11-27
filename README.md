# TrustFlow

AI-assisted ordering, e-invoice and payment-verification app for vendors, SMEs
and customers. Pilot: Kedai Cetak Maju, a printing shop in Parit Raja.

BIC32203 Mobile Application Development, Group 15, UTHM, 2026/2027.

## Run

```
flutter pub get
flutter run
```

Sign in with the pre-filled account and choose a role: Customer, Shop owner or
Vendor. The role can also be switched on the Profile tab.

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

## Structure

- `lib/models.dart`: orders, products, incidents and formatting helpers
- `lib/state/`: Bloc cubits for the session (`app_cubit.dart`) and shop data (`shop_cubit.dart`)
- `lib/services.dart`: payment and AI services behind interfaces
- `lib/pdf_documents.dart`: PDF quotation, e-invoice and e-receipt with a verification QR
- `lib/widgets.dart`: shared widgets (status chips, order tracker, pill tabs, QR)

## Current status

Working in the app:
- All 12 screens for the three roles
- Rules-based receipt check, QR Guard and AI order intake
- Real PDF export and sharing, and scannable verification QR codes
- English/BM, large text, dark mode, portrait and landscape

Still to connect:
- Firebase Auth and Firestore (data is in memory and resets on restart)
- Hive offline cache
- Cloud Functions for the PayPal sandbox and the language-model explanation
- Camera scanning (labelled test receipts and QR codes are used for now)
- Map API for geocoding and directions

## Tests

```
flutter test
```

The tests open every screen at four screen sizes, with normal and large text
and in dark mode, and run the main flows: AI order intake, PayPal checkout,
receipt check, QR Guard and vendor e-invoice.
