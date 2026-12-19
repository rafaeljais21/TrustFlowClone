import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trustflow/data/local_store.dart';
import 'package:trustflow/data/memory_repository.dart';
import 'package:trustflow/data/repository.dart';
import 'package:trustflow/models.dart';
import 'package:trustflow/pdf_documents.dart';
import 'package:trustflow/screens/ai_check.dart';
import 'package:trustflow/screens/checkout.dart';
import 'package:trustflow/screens/dashboard.dart';
import 'package:trustflow/screens/documents.dart';
import 'package:trustflow/screens/home.dart';
import 'package:trustflow/screens/lock.dart';
import 'package:trustflow/screens/login.dart';
import 'package:trustflow/screens/map.dart';
import 'package:trustflow/screens/order_detail.dart';
import 'package:trustflow/screens/orders.dart';
import 'package:trustflow/screens/paypal_webview.dart';
import 'package:trustflow/screens/products.dart';
import 'package:trustflow/screens/profile.dart';
import 'package:trustflow/screens/quote.dart';
import 'package:trustflow/screens/vendor.dart';
import 'package:trustflow/screens/verify_shop.dart';
import 'package:trustflow/state/app_cubit.dart';
import 'package:trustflow/state/shop_cubit.dart';
import 'package:trustflow/services.dart';
import 'package:trustflow/theme.dart';
import 'package:trustflow/trust.dart';

const _sizes = {
  'small phone': Size(320, 640),
  'phone': Size(412, 915),
  'landscape': Size(800, 360),
  'tablet': Size(1024, 768),
};

Future<void> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(412, 915),
  double textScale = 1,
  ShopCubit? shop,
  bool dark = false,
  bool highContrast = false,
  String email = 'harrish@example.com',
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final app = AppCubit(MemoryAuthRepository());
  await app.signIn(email, 'TrustFlow2026!');
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider.value(value: app),
        BlocProvider.value(value: shop ?? _demoShop()),
      ],
      child: MaterialApp(
        theme: buildTheme(dark ? Brightness.dark : Brightness.light, highContrast: highContrast),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ShopCubit _demoShop() => ShopCubit(MemoryShopRepository.demo())..connect();

ShopCubit _shopWithCart() => _demoShop()
  ..addToCart(
    const CartItem(productId: 'p-wedding', name: 'Wedding card A6', spec: '300gsm art card', qty: 200, unitPrice: 1.7),
  );

/// Screens named "owner …" are checked while signed in as the owner.
String _emailFor(String screen) => screen.startsWith('owner') ? 'owner@trustflow.test' : 'harrish@example.com';

void main() {
  final screens = <String, Widget Function()>{
    'login': () => const LoginScreen(),
    'customer home': () => CustomerHomeScreen(onStartOrder: () {}, onSeeOrders: () {}),
    'owner today': () => OwnerTodayScreen(onSeeOrders: () {}, onSeeProducts: () {}),
    'order trail': () => const OrderDetailScreen(orderId: 'TF-0148'),
    'ready order trail': () => const OrderDetailScreen(orderId: 'TF-0139'),
    'owner order trail': () => const OrderDetailScreen(orderId: 'TF-0148'),
    'orders': () => const OrdersScreen(),
    'owner orders': () => const OrdersScreen(ownerMode: true),
    'e-invoice': () => const DocumentsScreen(orderId: 'TF-0142'),
    'e-receipt': () => const DocumentsScreen(orderId: 'TF-0142', initialType: DocType.receipt),
    'quote': () => const QuoteScreen(),
    'checkout': () => const CheckoutScreen(),
    'map': () => const MapScreen(initial: FulfilmentChoice.pickup()),
    'verify shop': () => const VerifyShopScreen(),
    'dashboard': () => const DashboardScreen(),
    'ai check': () => const AiCheckScreen(),
    'products': () => const ProductsScreen(),
    'vendor portal': () => const VendorPortalScreen(),
    'vendor invoices': () => const VendorInvoicesScreen(),
    'profile': () => const ProfileScreen(),
  };

  // Any overflow or build error during these pumps fails the test.
  group('every screen lays out without errors', () {
    for (final MapEntry(key: sizeName, value: size) in _sizes.entries) {
      for (final scale in [1.0, 1.3]) {
        for (final MapEntry(key: name, value: build) in screens.entries) {
          testWidgets('$name, $sizeName, text ×$scale', (tester) async {
            await pumpScreen(
              tester,
              build(),
              size: size,
              textScale: scale,
              shop: _shopWithCart(),
              email: _emailFor(name),
            );
          });
        }
      }
    }
    for (final MapEntry(key: name, value: build) in screens.entries) {
      testWidgets('$name, dark mode', (tester) async {
        await pumpScreen(tester, build(), dark: true, shop: _shopWithCart(), email: _emailFor(name));
      });
    }
  });

  group('flows', () {
    testWidgets('AI intake fills the quote form', (tester) async {
      await pumpScreen(tester, const QuoteScreen());
      await tester.tap(find.text('Fill form with AI'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('AI filled 4 fields'), findsOneWidget);
      expect(find.widgetWithText(TextField, '200'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Thursday'), findsOneWidget);
    });

    testWidgets('PayPal checkout places an order the shop must confirm', (tester) async {
      final shop = _shopWithCart();
      await pumpScreen(tester, const CheckoutScreen(), shop: shop);
      await tester.tap(find.text('Pay RM 340.00 with PayPal'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Payment sent'), findsOneWidget);
      expect(shop.state.cart, isEmpty);
      // The phone's word is not proof: unpaid until the owner confirms.
      expect(shop.state.orders.first.paid, isFalse);
      expect(shop.state.orders.first.paymentRef, isNotNull);
      expect(ownerNextStep(shop.state.orders.first)!.label, 'Confirm online payment');
      // The server prices the order from the product list, not from the cart.
      expect(shop.state.orders.first.total, 340);
    });

    testWidgets('scheduled transfer is high risk and saved as an incident', (tester) async {
      final shop = _demoShop();
      await pumpScreen(tester, const AiCheckScreen(), shop: shop);
      final before = shop.state.incidents.length;
      await tester.tap(find.text('Use a test receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scheduled transfer'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('High risk'), findsOneWidget);
      expect(shop.state.incidents.length, before + 1);
    });

    testWidgets('swapped QR sticker is caught', (tester) async {
      await pumpScreen(tester, const VerifyShopScreen());
      await tester.tap(find.byIcon(Icons.qr_code_2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use a test code'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sticker found on the table'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Do not pay: QR does not match'), findsOneWidget);
    });

    testWidgets('shop code dialog opens and closes cleanly', (tester) async {
      await pumpScreen(tester, const VerifyShopScreen());
      await tester.tap(find.text('Enter code'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'KCM-PR-001');
      await tester.tap(find.text('Check'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Registered merchant'), findsOneWidget);
    });

    testWidgets('vendor sends a new e-invoice with the next number', (tester) async {
      final shop = _demoShop();
      await pumpScreen(tester, const VendorInvoicesScreen(), shop: shop);
      await tester.tap(find.text('New e-invoice'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '250');
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(shop.state.vendorInvoices.first.id, 'INV-V-0022');
      expect(find.text('INV-V-0022'), findsOneWidget);
    });

    testWidgets('owner moves an order to the next stage', (tester) async {
      final shop = _demoShop();
      await pumpScreen(tester, const OrdersScreen(ownerMode: true), shop: shop);
      await tester.tap(find.text('Mark as ready').first);
      await tester.pumpAndSettle();
      expect(shop.state.orders.firstWhere((o) => o.id == 'TF-0142').stage, OrderStage.ready);
    });
  });

  group('QR parsing', () {
    test('reads payee and merchant name from a DuitNow EMVCo QR', () {
      String f(String tag, String v) => '$tag${v.length.toString().padLeft(2, '0')}$v';
      final qr =
          '${f('00', '01')}${f('01', '12')}'
          '${f('26', f('00', 'A0000006150001') + f('02', 'DN-6012-8843'))}'
          '${f('59', 'Kedai Cetak Maju Sdn Bhd')}${f('60', 'Batu Pahat')}6304ABCD';
      final r = parseMerchantQr(qr);
      expect(r.payee, 'DN-6012-8843');
      expect(r.name, 'Kedai Cetak Maju Sdn Bhd');
    });

    test('a malformed QR does not crash the parser', () {
      expect(parseMerchantQr('000201269999').payee, '');
    });
  });

  group('e-receipt QR', () {
    final paid = ShopOrder(
      id: 'TF-0139',
      title: 'Banner',
      customer: 'A',
      stage: OrderStage.ready,
      subtotal: 120,
      created: DateTime(2026, 11, 20),
      paid: true,
    );

    test('a genuine receipt matches the live order', () {
      expect(checkDocumentQr(verificationPayload(DocType.receipt, paid), [paid]).result, DocumentCheck.genuine);
    });

    test('a changed amount, a missing order or an unpaid order is caught', () {
      expect(checkDocumentQr('TRUSTFLOW|RC-2026-0139|TF-0139|360.00', [paid]).result, DocumentCheck.altered);
      expect(checkDocumentQr('TRUSTFLOW|RC-2026-9999|TF-9999|50.00', [paid]).result, DocumentCheck.unknownOrder);
      final unpaid = paid.copyWith(paid: false);
      expect(
        checkDocumentQr(verificationPayload(DocType.receipt, unpaid), [
          ShopOrder(
            id: unpaid.id,
            title: unpaid.title,
            customer: unpaid.customer,
            stage: unpaid.stage,
            subtotal: unpaid.subtotal,
            created: unpaid.created,
          ),
        ]).result,
        DocumentCheck.notPaid,
      );
      expect(checkDocumentQr('hello', [paid]).result, DocumentCheck.notTrustFlow);
    });
  });

  group('trust trail', () {
    testWidgets('customer approves artwork from the order trail', (tester) async {
      final shop = _demoShop();
      await pumpScreen(tester, const OrderDetailScreen(orderId: 'TF-0148'), shop: shop);
      expect(find.text('Trust trail'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Approve artwork'));
      await tester.pumpAndSettle();
      expect(shop.state.orders.firstWhere((o) => o.id == 'TF-0148').stage, OrderStage.printing);
    });

    testWidgets('customer home lists what needs them', (tester) async {
      await pumpScreen(tester, CustomerHomeScreen(onStartOrder: () {}, onSeeOrders: () {}));
      expect(find.text('Needs you'), findsOneWidget);
      expect(find.textContaining('Approve artwork'), findsOneWidget);
      expect(find.textContaining('Show pickup QR'), findsOneWidget);
    });

    test('an unpaid ready order asks the owner to check payment, not hand over', () {
      final o = ShopOrder(
        id: 'TF-9',
        title: 'Flyers',
        customer: 'A',
        stage: OrderStage.ready,
        subtotal: 10,
        created: DateTime(2026),
      );
      expect(ownerNextStep(o)!.label, 'Check payment');
      expect(ownerNextStep(o.copyWith(paid: true))!.label, 'Scan pickup QR');
      expect(customerNextStep(o)!.label, 'Pay and collect');
    });

    test('a flagged receipt shows on the trail and blocks handover', () {
      final o = ShopOrder(
        id: 'TF-9',
        title: 'Flyers',
        customer: 'A',
        stage: OrderStage.printing,
        subtotal: 10,
        created: DateTime(2026),
      );
      final inc = [
        Incident(id: 'i', title: 'x', detail: '', orderId: 'TF-9', time: DateTime(2026), kind: IncidentKind.receipt),
      ];
      expect(trustTrail(o, incidents: inc)[1].state, CheckpointState.flagged);
      expect(ownerNextStep(o, incidents: inc)!.label, 'Payment flagged');
      expect(pickupMatches(pickupPayload(o), o), isTrue);
    });

    testWidgets('owner hands over a paid ready order only with the right pickup QR', (tester) async {
      final shop = _demoShop();
      await pumpScreen(
        tester,
        const OrderDetailScreen(orderId: 'TF-0139'),
        shop: shop,
        email: 'owner@trustflow.test',
      );
      await tester.tap(find.text('Open scanner'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use a test code'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pickup QR for #TF-0148'));
      await tester.pumpAndSettle();
      expect(find.text('Wrong pickup QR'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(shop.state.orders.firstWhere((o) => o.id == 'TF-0139').stage, OrderStage.ready);
      await tester.tap(find.text('Open scanner'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use a test code'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pickup QR for #TF-0139'));
      await tester.pumpAndSettle();
      expect(shop.state.orders.firstWhere((o) => o.id == 'TF-0139').stage, OrderStage.done);
    });
  });

  group('kept on the phone', () {
    test('settings survive closing the app', () {
      final store = MemoryLocalStore();
      AppCubit(MemoryAuthRepository(), store: store)
        ..setDarkMode(true)
        ..setMalay(true)
        ..setBiometricLock(true);
      final reopened = AppCubit(MemoryAuthRepository(), store: store).state;
      expect(reopened.darkMode, isTrue);
      expect(reopened.malay, isTrue);
      expect(reopened.biometricLock, isTrue);
      expect(reopened.largeText, isFalse);
    });

    test('the cart survives closing the app and is cleared at sign-out', () async {
      final store = MemoryLocalStore();
      const item = CartItem(
        productId: 'p-flyer',
        name: 'Flyer',
        spec: 'A5',
        qty: 500,
        unitPrice: 0.4,
        lamination: true,
      );
      ShopCubit(MemoryShopRepository.demo(), store: store)
        ..connect()
        ..addToCart(item);
      final reopened = ShopCubit(MemoryShopRepository.demo(), store: store)..connect();
      expect(reopened.state.cart.single.qty, 500);
      expect(reopened.state.cart.single.lamination, isTrue);
      reopened.disconnect();
      expect(store.loadCart(), isEmpty);
    });

    test('cart items round-trip through JSON', () {
      const item = CartItem(productId: 'p', name: 'N', spec: 'S', qty: 3, unitPrice: 1.5);
      final back = cartItemFromJson(cartItemToJson(item));
      expect((back.productId, back.qty, back.unitPrice, back.lamination), ('p', 3, 1.5, false));
    });

    testWidgets('fingerprint lock covers the app until unlocked', (tester) async {
      final store = MemoryLocalStore()..setBool(Prefs.biometricLock, true);
      final app = AppCubit(MemoryAuthRepository(), store: store);
      await tester.pumpWidget(
        BlocProvider.value(
          value: app,
          child: const MaterialApp(home: AppLockGate(child: Text('secret orders'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('TrustFlow is locked'), findsOneWidget);
      expect(find.text('secret orders'), findsNothing);
      app.setBiometricLock(false);
      await tester.pumpAndSettle();
      expect(find.text('secret orders'), findsOneWidget);
    });
  });

  group('state', () {
    test('marking an order paid adds it to sales for today once', () async {
      final shop = _demoShop();
      await Future<void>.delayed(Duration.zero);
      final before = shop.state.weekSales.last;
      await shop.markPaid('TF-0148');
      await shop.markPaid('TF-0148');
      await Future<void>.delayed(Duration.zero);
      expect(shop.state.weekSales.last, before + 215);
    });

    test('the server refuses a stale stage update', () async {
      final shop = _demoShop();
      await Future<void>.delayed(Duration.zero);
      final order = shop.state.orders.firstWhere((o) => o.id == 'TF-0142');
      await shop.advanceStage(order);
      // A second tap with the old stage must not skip ahead.
      await expectLater(shop.advanceStage(order), throwsA(isA<AppException>()));
      await Future<void>.delayed(Duration.zero);
      expect(shop.state.orders.firstWhere((o) => o.id == 'TF-0142').stage, OrderStage.ready);
    });

    test('signing up cannot grant the owner role', () async {
      final app = AppCubit(MemoryAuthRepository());
      await app.signUp(name: 'Mallory', email: 'mallory@example.com', password: 'longpassword', role: Role.owner);
      expect(app.state.role, Role.customer);
    });

    test('every document type builds a PDF', () async {
      final shop = _demoShop();
      await Future<void>.delayed(Duration.zero);
      final order = shop.state.orders.first;
      for (final type in DocType.values) {
        final bytes = await buildDocumentPdf(type, order);
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      }
    });
  });

  group('PayPal integration', () {
    testWidgets('customer can pay an unpaid quote order with PayPal', (tester) async {
      final shop = _demoShop();
      final quote = await shop.requestQuote(productId: 'p-flyer', qty: 100, lamination: false);
      await tester.pump();

      await pumpScreen(tester, OrderDetailScreen(orderId: quote.id), shop: shop);
      await tester.tap(find.text('Pay RM 43.00 with PayPal'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(shop.state.orders.firstWhere((o) => o.id == quote.id).paid, isTrue);
    });

    testWidgets('server-confirmed PayPal checkout marks order paid immediately', (tester) async {
      final prev = paymentService;
      addTearDown(() => paymentService = prev);
      paymentService = _FakeServerPaymentService(
        result: PaymentResult(
          success: true,
          reference: 'CAP-998877',
          order: ShopOrder(
            id: 'TF-0900',
            title: 'Wedding card A6 × 200',
            customer: 'Harrish Govind',
            stage: OrderStage.pending,
            subtotal: 340,
            note: 'Paid via PayPal · verified',
            paid: true,
            paymentRef: 'CAP-998877',
            paidAt: DateTime(2026, 12, 19),
            created: DateTime(2026, 12, 19),
          ),
        ),
      );

      final shop = _shopWithCart();
      await pumpScreen(tester, const CheckoutScreen(), shop: shop);
      await tester.tap(find.text('Pay RM 340.00 with PayPal'));
      await tester.pumpAndSettle();
      expect(find.text('Payment confirmed'), findsOneWidget);
      expect(shop.state.cart, isEmpty);
      expect(shop.state.orders.first.id, 'TF-0900');
      expect(shop.state.orders.first.paid, isTrue);
      expect(shop.state.orders.first.paymentRef, 'CAP-998877');
    });

    testWidgets('cancelling PayPal checkout keeps the cart and charges nothing', (tester) async {
      final prev = paymentService;
      addTearDown(() => paymentService = prev);
      paymentService = const _FakeServerPaymentService(
        result: PaymentResult(success: false, reference: '', cancelled: true),
      );

      final shop = _shopWithCart();
      await pumpScreen(tester, const CheckoutScreen(), shop: shop);
      await tester.tap(find.text('Pay RM 340.00 with PayPal'));
      await tester.pumpAndSettle();
      expect(find.text('PayPal checkout cancelled. Nothing was charged.'), findsOneWidget);
      expect(shop.state.cart, hasLength(1));
    });

    testWidgets('Shop Pro upgrade triggers PayPal flow', (tester) async {
      await pumpScreen(tester, const ProfileScreen());
      await tester.tap(find.text('Shop Pro'));
      await tester.pumpAndSettle();
      expect(find.text('Upgrade to Shop Pro'), findsOneWidget);
      await tester.tap(find.text('Subscribe'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.textContaining('You are on Shop Pro'), findsOneWidget);
    });

    testWidgets('PayPalWebViewScreen builds cleanly in test mode', (tester) async {
      await pumpScreen(
        tester,
        const PayPalWebViewScreen(
          approveUrl: 'https://www.sandbox.paypal.com/checkoutnow?token=TEST',
          returnUrl: 'https://trustflow.local/paypal-return',
          cancelUrl: 'https://trustflow.local/paypal-cancel',
          paypalOrderId: 'TEST',
        ),
      );
      expect(find.text('PayPal Checkout'), findsOneWidget);
      expect(find.text('Secured by PayPal'), findsOneWidget);
    });
  });
}

class _FakeServerPaymentService implements PaymentService {
  const _FakeServerPaymentService({required this.result});

  final PaymentResult result;

  @override
  Future<PaymentResult> pay({required double amount, required String description}) async => result;

  @override
  Future<PaymentResult> payForCart({
    required BuildContext context,
    required List<CartItem> items,
    required double deliveryFee,
  }) async => result;

  @override
  Future<PaymentResult> payForExistingOrder({required BuildContext context, required ShopOrder order}) async => result;

  @override
  Future<PaymentResult> payForProPlan({required BuildContext context}) async => result;
}
