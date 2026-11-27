import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trustflow/data/memory_repository.dart';
import 'package:trustflow/data/repository.dart';
import 'package:trustflow/models.dart';
import 'package:trustflow/pdf_documents.dart';
import 'package:trustflow/screens/ai_check.dart';
import 'package:trustflow/screens/checkout.dart';
import 'package:trustflow/screens/dashboard.dart';
import 'package:trustflow/screens/documents.dart';
import 'package:trustflow/screens/login.dart';
import 'package:trustflow/screens/map.dart';
import 'package:trustflow/screens/orders.dart';
import 'package:trustflow/screens/products.dart';
import 'package:trustflow/screens/profile.dart';
import 'package:trustflow/screens/quote.dart';
import 'package:trustflow/screens/vendor.dart';
import 'package:trustflow/screens/verify_shop.dart';
import 'package:trustflow/state/app_cubit.dart';
import 'package:trustflow/state/shop_cubit.dart';
import 'package:trustflow/theme.dart';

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
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final app = AppCubit(MemoryAuthRepository());
  await app.signIn('harrish@example.com', 'TrustFlow2026!');
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider.value(value: app),
        BlocProvider.value(value: shop ?? _demoShop()),
      ],
      child: MaterialApp(
        theme: buildTheme(dark ? Brightness.dark : Brightness.light),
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

void main() {
  final screens = <String, Widget Function()>{
    'login': () => const LoginScreen(),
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
            await pumpScreen(tester, build(), size: size, textScale: scale, shop: _shopWithCart());
          });
        }
      }
    }
    for (final MapEntry(key: name, value: build) in screens.entries) {
      testWidgets('$name, dark mode', (tester) async {
        await pumpScreen(tester, build(), dark: true, shop: _shopWithCart());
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

    testWidgets('PayPal checkout places a paid order', (tester) async {
      final shop = _shopWithCart();
      await pumpScreen(tester, const CheckoutScreen(), shop: shop);
      await tester.tap(find.text('Pay RM 340.00 with PayPal'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Payment received'), findsOneWidget);
      expect(shop.state.cart, isEmpty);
      expect(shop.state.orders.first.paid, isTrue);
      // The server prices the order from the product list, not from the cart.
      expect(shop.state.orders.first.total, 340);
    });

    testWidgets('scheduled transfer is high risk and saved as an incident', (tester) async {
      final shop = _demoShop();
      await pumpScreen(tester, const AiCheckScreen(), shop: shop);
      final before = shop.state.incidents.length;
      await tester.tap(find.text('Camera'));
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
      await tester.tap(find.text('Move to Ready').first);
      await tester.pumpAndSettle();
      expect(shop.state.orders.firstWhere((o) => o.id == 'TF-0142').stage, OrderStage.ready);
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
}
