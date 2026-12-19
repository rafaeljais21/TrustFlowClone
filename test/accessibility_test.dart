import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trustflow/screens/checkout.dart';
import 'package:trustflow/screens/dashboard.dart';
import 'package:trustflow/screens/home.dart';
import 'package:trustflow/screens/login.dart';
import 'package:trustflow/screens/orders.dart';
import 'package:trustflow/screens/paypal_webview.dart';
import 'package:trustflow/screens/products.dart';
import 'package:trustflow/screens/profile.dart';
import 'package:trustflow/screens/quote.dart';
import 'package:trustflow/screens/vendor.dart';
import 'package:trustflow/screens/verify_shop.dart';
import 'package:trustflow/widgets.dart';

import 'screens_test.dart' show pumpScreen;

void main() {
  final screens = <String, Widget Function()>{
    'login': () => const LoginScreen(),
    'customer home': () => CustomerHomeScreen(onStartOrder: () {}, onSeeOrders: () {}),
    'owner today': () => OwnerTodayScreen(onSeeOrders: () {}, onSeeProducts: () {}),
    'orders': () => const OrdersScreen(),
    'quote': () => const QuoteScreen(),
    'checkout': () => const CheckoutScreen(),
    'verify shop': () => const VerifyShopScreen(),
    'dashboard': () => const DashboardScreen(),
    'products': () => const ProductsScreen(),
    'vendor portal': () => const VendorPortalScreen(),
    'profile': () => const ProfileScreen(),
    'paypal webview': () => const PayPalWebViewScreen(
      approveUrl: 'https://www.sandbox.paypal.com/checkoutnow?token=TEST',
      returnUrl: 'https://trustflow.local/paypal-return',
      cancelUrl: 'https://trustflow.local/paypal-cancel',
      paypalOrderId: 'TEST',
    ),
  };

  for (final MapEntry(key: name, value: build) in screens.entries) {
    for (final dark in [false, true]) {
      testWidgets('$name meets accessibility guidelines${dark ? ', dark' : ''}', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpScreen(
          tester,
          build(),
          dark: dark,
          email: name.startsWith('owner') ? 'owner@trustflow.test' : 'harrish@example.com',
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }

    for (final dark in [false, true]) {
      testWidgets('$name is readable in high contrast${dark ? ', dark' : ''}', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpScreen(
          tester,
          build(),
          dark: dark,
          highContrast: true,
          email: name.startsWith('owner') ? 'owner@trustflow.test' : 'harrish@example.com',
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }

    testWidgets('$name fits at double text size', (tester) async {
      await pumpScreen(tester, build(), textScale: 2);
    });
  }

  testWidgets('the high contrast switch is on the profile screen and turns on', (tester) async {
    await pumpScreen(tester, const ProfileScreen());
    final tile = find.widgetWithText(SwitchListTile, 'High contrast');
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
  });

  testWidgets('"Remove animations" on the phone stops movement', (tester) async {
    late Duration duration;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(
          builder: (context) {
            duration = motionDuration(context, 300);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(duration, Duration.zero);
  });
}
