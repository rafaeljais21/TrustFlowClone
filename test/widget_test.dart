import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trustflow/main.dart';
import 'package:trustflow/models.dart';
import 'package:trustflow/services.dart';

void main() {
  group('AI order intake', () {
    test('reads a Bahasa Melayu WhatsApp order', () async {
      final draft = await LocalAiService().parseOrder(
        'Bos, nak cetak 200 kad kahwin A6, kertas 300gsm, siap sebelum Khamis ye',
      );
      expect(draft.productId, 'p-wedding');
      expect(draft.qty, 200); // not the 6 in "A6" or the 300 in "300gsm"
      expect(draft.paper, '300gsm art card');
      expect(draft.deadline, 'Thursday');
      expect(draft.filled, 4);
    });
  });

  group('Receipt check', () {
    final ai = LocalAiService();

    test('clean receipt is low risk', () async {
      final r = await ai.checkReceipt(sampleReceipts[0], expectedAmount: 215, seenReferences: {});
      expect(r.level, RiskLevel.low);
    });

    test('reused reference and odd time means check carefully', () async {
      final r = await ai.checkReceipt(sampleReceipts[1], expectedAmount: 215, seenReferences: {'DN2611220931'});
      expect(r.level, RiskLevel.check);
    });

    test('scheduled transfer is high risk', () async {
      final r = await ai.checkReceipt(sampleReceipts[2], expectedAmount: 215, seenReferences: {});
      expect(r.level, RiskLevel.high);
    });
  });

  group('QR Guard', () {
    test('matches the registered shop and catches a swapped sticker', () async {
      final ai = LocalAiService();
      expect((await ai.checkQr(qrSamples[0].payload, kShop)).ok, isTrue);
      expect((await ai.checkQr(qrSamples[1].payload, kShop)).ok, isFalse);
      expect((await ai.checkQr('CODE|KCM-PR-001', kShop)).ok, isTrue);
    });
  });

  test('ringgit formatting', () {
    expect(rm(1240), 'RM 1,240.00');
    expect(rm(0.43), 'RM 0.43');
  });

  Future<void> signIn(WidgetTester tester, Size logicalSize) async {
    tester.view.physicalSize = logicalSize * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const TrustFlowApp());
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
  }

  testWidgets('landscape uses a navigation rail', (tester) async {
    await signIn(tester, const Size(800, 380));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('splash, sign in as customer, see orders', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const TrustFlowApp());
    expect(find.text('TrustFlow'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1300)); // splash
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('My orders'), findsOneWidget);
    expect(find.text('Wedding invite cards × 200'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
