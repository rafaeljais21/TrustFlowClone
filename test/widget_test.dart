import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trustflow/data/memory_repository.dart';
import 'package:trustflow/main.dart';
import 'package:trustflow/models.dart';
import 'package:trustflow/receipt_reader.dart';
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
      final r = await ai.checkReceipt(sampleReceipts[0].toFields(215), expectedAmount: 215, seenReferences: {});
      expect(r.level, RiskLevel.low);
    });

    test('reused reference and odd time means check carefully', () async {
      final r = await ai.checkReceipt(
        sampleReceipts[1].toFields(215),
        expectedAmount: 215,
        seenReferences: {'DN2611220931'},
      );
      expect(r.level, RiskLevel.check);
    });

    test('scheduled transfer is high risk', () async {
      final r = await ai.checkReceipt(sampleReceipts[2].toFields(215), expectedAmount: 215, seenReferences: {});
      expect(r.level, RiskLevel.high);
    });
  });

  group('Receipt OCR text', () {
    const maybank = '''
Transfer Successful
Amount RM 215.00
Reference No.
MB2611271045
27 Nov 2026, 10:45 AM
Service fee RM 0.00
''';

    test('reads amount, reference, status and time from a transfer receipt', () {
      final f = parseReceiptText(maybank);
      expect(f.amount, 215);
      expect(f.reference, 'MB2611271045');
      expect(f.status, 'Successful');
      expect(f.paidAt, DateTime(2026, 11, 27, 10, 45));
    });

    test('a genuine-looking receipt read a few minutes later is low risk', () {
      final r = scoreReceipt(
        parseReceiptText(maybank),
        expectedAmount: 215,
        seenReferences: {},
        now: DateTime(2026, 11, 27, 10, 49),
      );
      expect(r.level, RiskLevel.low);
    });

    test('scheduled and unsuccessful wording is caught, not mistaken for successful', () {
      expect(parseReceiptText('Transfer Unsuccessful RM 10.00').status, 'Unsuccessful');
      expect(parseReceiptText('Scheduled transfer RM 10.00 on 28/11/2026 09:00').status, 'Scheduled');
      expect(parseReceiptText('Scheduled transfer 28/11/2026 09:00').paidAt, DateTime(2026, 11, 28, 9));
    });

    test('an unreadable image is never low risk', () {
      final r = scoreReceipt(parseReceiptText('blurry'), expectedAmount: 215, seenReferences: {});
      expect(r.level, RiskLevel.check);
    });

    test('wrong amount is high risk', () {
      final r = scoreReceipt(
        parseReceiptText('Successful RM 2,150.00 Ref: ABC12345 27 Nov 2026 10:45'),
        expectedAmount: 215,
        seenReferences: {},
        now: DateTime(2026, 11, 27, 10, 50),
      );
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

  Widget app() => TrustFlowApp(auth: MemoryAuthRepository(), shop: MemoryShopRepository.demo());

  Future<void> signIn(WidgetTester tester, Size logicalSize, {String password = 'TrustFlow2026!'}) async {
    tester.view.physicalSize = logicalSize * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 1300)); // splash
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(1), password);
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
  }

  testWidgets('landscape uses a navigation rail', (tester) async {
    await signIn(tester, const Size(800, 380));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('splash, sign in as customer, see home', (tester) async {
    await signIn(tester, const Size(360, 780));
    expect(find.text('Needs you'), findsOneWidget);
    expect(find.text('Business flyers A5 × 500'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('wrong password shows a message and stays on login', (tester) async {
    await signIn(tester, const Size(360, 780), password: 'not-the-password');
    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('picking Shop owner signs in to the owner Today screen', (tester) async {
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shop owner'));
    await tester.pump();
    expect(find.text('owner@trustflow.test'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(1), 'TrustFlow2026!');
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsWidgets);
    expect(find.text('Check a payment'), findsOneWidget);
  });
}
