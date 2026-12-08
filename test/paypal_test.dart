import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trustflow/data/memory_repository.dart';
import 'package:trustflow/data/repository.dart';
import 'package:trustflow/models.dart';
import 'package:trustflow/paypal_flow.dart';
import 'package:trustflow/screens/checkout.dart';
import 'package:trustflow/screens/profile.dart';
import 'package:trustflow/services.dart';
import 'package:trustflow/state/app_cubit.dart';
import 'package:trustflow/state/shop_cubit.dart';
import 'package:trustflow/theme.dart';

import 'screens_test.dart' show pumpScreen;

class _FakeServerPayPalService implements PaymentService {
  _FakeServerPayPalService({this.pendingAttemptsBeforeComplete = 0, this.failStart = false});

  final int pendingAttemptsBeforeComplete;
  final bool failStart;

  int captureCalls = 0;
  int confirmSubCalls = 0;
  int syncSubCalls = 0;
  int cancelSubCalls = 0;
  bool activeSub = false;
  String? subId;

  @override
  Future<CheckoutSession> startCheckout({required List<CartItem> items, required double deliveryFee}) async {
    if (failStart) {
      throw const AppException('PayPal Sandbox keys are not set yet.');
    }
    final subtotal = items.fold<double>(0, (s, i) => s + i.total);
    return CheckoutSession(
      paypalOrderId: '5O190127TN364715T',
      total: subtotal + deliveryFee,
      approveUrl: Uri.parse('https://www.sandbox.paypal.com/checkoutnow?token=5O190127TN364715T'),
    );
  }

  @override
  Future<CheckoutCaptureResult> captureCheckout(String paypalOrderId) async {
    captureCalls++;
    if (captureCalls <= pendingAttemptsBeforeComplete) {
      return CheckoutCaptureResult(
        captured: false,
        reference: paypalOrderId,
        pendingApproval: true,
        message: 'PayPal has not received your approval yet.',
      );
    }
    final now = DateTime.now();
    return CheckoutCaptureResult(
      captured: true,
      reference: 'CAP-99887766',
      order: ShopOrder(
        id: 'TF-0201',
        title: 'Wedding card A6 × 200',
        customer: 'Harrish Govind',
        stage: OrderStage.pending,
        subtotal: 340,
        note: 'Paid via PayPal · verified',
        paid: true,
        paymentRef: 'CAP-99887766',
        paidAt: now,
        created: now,
      ),
    );
  }

  @override
  Future<SubscriptionSession> startSubscription() async {
    if (failStart) {
      throw const AppException('PayPal server function "paypal-subscription" is not deployed yet.');
    }
    subId = 'I-BW452GLLEP1G';
    return SubscriptionSession(
      subscriptionId: subId!,
      approveUrl: Uri.parse('https://www.sandbox.paypal.com/webapps/billing/subscriptions?ba_token=BA-TEST123'),
    );
  }

  @override
  Future<SubscriptionResult> confirmSubscription(String subscriptionId) async {
    confirmSubCalls++;
    if (confirmSubCalls <= pendingAttemptsBeforeComplete) {
      return SubscriptionResult(
        proPlan: false,
        status: 'pending',
        subscriptionId: subscriptionId,
        pendingApproval: true,
        message: 'PayPal is still waiting for your subscription approval.',
      );
    }
    activeSub = true;
    subId = subscriptionId;
    return SubscriptionResult(proPlan: true, status: 'active', subscriptionId: subscriptionId);
  }

  @override
  Future<SubscriptionResult> syncSubscription() async {
    syncSubCalls++;
    return SubscriptionResult(proPlan: activeSub, status: activeSub ? 'active' : 'cancelled', subscriptionId: subId);
  }

  @override
  Future<SubscriptionResult> cancelSubscription() async {
    cancelSubCalls++;
    activeSub = false;
    return SubscriptionResult(proPlan: false, status: 'cancelled', subscriptionId: subId);
  }
}

ShopCubit _shopWithWeddingCards() => ShopCubit(MemoryShopRepository.demo())
  ..connect()
  ..addToCart(
    const CartItem(productId: 'p-wedding', name: 'Wedding card A6', spec: '300gsm art card', qty: 200, unitPrice: 1.7),
  );

void main() {
  final defaultLauncher = paypalUrlLauncher;

  tearDown(() {
    paymentService = LocalPaymentService();
    paypalUrlLauncher = defaultLauncher;
  });

  group('PayPal Sandbox checkout (server-verified)', () {
    testWidgets('opens PayPal Sandbox approval sheet, handles pending retry, and confirms paid order', (tester) async {
      final fake = _FakeServerPayPalService(pendingAttemptsBeforeComplete: 1);
      final openedUrls = <Uri>[];
      paymentService = fake;
      paypalUrlLauncher = (uri) async {
        openedUrls.add(uri);
        return true;
      };

      final shop = _shopWithWeddingCards();
      await pumpScreen(tester, const CheckoutScreen(), shop: shop);

      await tester.tap(find.text('Pay RM 340.00 with PayPal'));
      await tester.pumpAndSettle();

      // Approval sheet opens and launches the Sandbox checkout URL.
      expect(find.text('Pay with PayPal Sandbox'), findsOneWidget);
      expect(find.text('5O190127TN364715T'), findsOneWidget);
      expect(openedUrls.single.host, 'www.sandbox.paypal.com');

      // First tap before user finishes approving in PayPal -> calm pending notice.
      await tester.tap(find.text("I've approved it — Complete payment"));
      await tester.pumpAndSettle();
      expect(find.text('PayPal has not received your approval yet.'), findsOneWidget);
      expect(shop.state.cart, isNotEmpty);

      // Second tap after user approves -> server captures and marks order paid.
      await tester.tap(find.text("I've approved it — Complete payment"));
      await tester.pumpAndSettle();
      expect(find.text('Payment confirmed'), findsOneWidget);
      expect(find.textContaining('CAP-99887766'), findsOneWidget);
      expect(shop.state.cart, isEmpty);
      expect(shop.state.orders.first.id, 'TF-0201');
      expect(shop.state.orders.first.paid, isTrue);
      expect(shop.state.orders.first.paymentRef, 'CAP-99887766');
    });

    testWidgets('cancelling the approval sheet keeps the cart and charges nothing', (tester) async {
      paymentService = _FakeServerPayPalService();
      paypalUrlLauncher = (_) async => true;

      final shop = _shopWithWeddingCards();
      await pumpScreen(tester, const CheckoutScreen(), shop: shop);

      await tester.tap(find.text('Pay RM 340.00 with PayPal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('PayPal checkout cancelled. Nothing was charged.'), findsOneWidget);
      expect(shop.state.cart, hasLength(1));
    });

    testWidgets('shows a clear message when PayPal secrets are missing', (tester) async {
      paymentService = _FakeServerPayPalService(failStart: true);
      final shop = _shopWithWeddingCards();
      await pumpScreen(tester, const CheckoutScreen(), shop: shop);

      await tester.tap(find.text('Pay RM 340.00 with PayPal'));
      await tester.pumpAndSettle();

      expect(find.text('PayPal Sandbox keys are not set yet.'), findsOneWidget);
      expect(shop.state.cart, hasLength(1));
    });
  });

  group('PayPal Sandbox subscription (Shop Pro)', () {
    testWidgets('subscribes, shows Active badge + ID, checks status, and cancels back to Free', (tester) async {
      final fake = _FakeServerPayPalService(pendingAttemptsBeforeComplete: 1);
      final openedUrls = <Uri>[];
      paymentService = fake;
      paypalUrlLauncher = (uri) async {
        openedUrls.add(uri);
        return true;
      };

      await pumpScreen(tester, const ProfileScreen());

      // Tap Shop Pro card -> Subscribe.
      await tester.tap(find.text('Shop Pro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Subscribe'));
      await tester.pumpAndSettle();

      expect(find.text('Subscribe in PayPal Sandbox'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PayPalApprovalSheet<SubscriptionResult>),
          matching: find.text('I-BW452GLLEP1G'),
        ),
        findsOneWidget,
      );
      expect(openedUrls.single.host, 'www.sandbox.paypal.com');

      // First check is pending; second check activates Shop Pro.
      await tester.tap(find.text("I've subscribed — Activate Shop Pro"));
      await tester.pumpAndSettle();
      expect(find.text('PayPal is still waiting for your subscription approval.'), findsOneWidget);

      await tester.tap(find.text("I've subscribed — Activate Shop Pro"));
      await tester.pumpAndSettle();

      expect(find.text('PayPal subscription'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('I-BW452GLLEP1G'), findsOneWidget);

      // Sync status with PayPal.
      await tester.tap(find.text('Check status'));
      await tester.pumpAndSettle();
      expect(fake.syncSubCalls, 1);
      expect(find.text('Shop Pro is active on PayPal.'), findsOneWidget);

      // Cancel subscription back to Free.
      await tester.tap(find.text('Cancel subscription'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel subscription'));
      await tester.pumpAndSettle();

      expect(fake.cancelSubCalls, 1);
      expect(find.text('Cancelled'), findsOneWidget);
    });
  });

  group('PayPal UI accessibility', () {
    for (final dark in [false, true]) {
      for (final highContrast in [false, true]) {
        testWidgets(
          'PayPalApprovalSheet meets accessibility guidelines (${dark ? 'dark' : 'light'}${highContrast ? ', high contrast' : ''})',
          (tester) async {
            paypalUrlLauncher = (_) async => true;
            final handle = tester.ensureSemantics();
            await pumpScreen(
              tester,
              Scaffold(
                body: PayPalApprovalSheet<bool>(
                  approveUrl: Uri.parse('https://www.sandbox.paypal.com/checkoutnow?token=TEST123'),
                  title: 'Pay with PayPal Sandbox',
                  summary: 'Wedding card A6 × 200 · RM 340.00',
                  referenceLabel: 'PayPal Order ID',
                  referenceId: 'TEST123',
                  confirmLabel: "I've approved it — Complete payment",
                  onVerify: () async => const PayPalVerifyOutcome.completed(true),
                ),
              ),
              dark: dark,
              highContrast: highContrast,
            );
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            handle.dispose();
          },
        );
      }
    }

    testWidgets('ProfileScreen with active PayPal subscription passes accessibility at 2x text', (tester) async {
      final handle = tester.ensureSemantics();
      final app = AppCubit(MemoryAuthRepository());
      await app.signIn('harrish@example.com', 'TrustFlow2026!');
      app.applySubscription(proPlan: true, subscriptionId: 'I-BW452GLLEP1G', status: 'active');

      tester.view.physicalSize = const Size(412, 915) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: app),
            BlocProvider.value(value: ShopCubit(MemoryShopRepository.demo())..connect()),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  });
}
