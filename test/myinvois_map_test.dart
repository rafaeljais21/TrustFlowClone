import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trustflow/data/repository.dart';
import 'package:trustflow/location.dart';
import 'package:trustflow/models.dart';
import 'package:trustflow/myinvois.dart';
import 'package:trustflow/screens/map.dart';

import 'screens_test.dart' show pumpScreen;

class _FakeLocation implements LocationService {
  _FakeLocation({this.denied = false});

  final bool denied;

  @override
  Future<LatLng> current() async {
    if (denied) throw const AppException('Location permission was not given.');
    return const LatLng(1.8537, 103.1089);
  }

  @override
  Future<Place?> search(String query) async =>
      query == 'nowhere' ? null : const Place(LatLng(1.87, 103.11), 'Jalan Universiti, Parit Raja');

  @override
  Future<String?> addressAt(LatLng point) async => 'Taman Universiti, Parit Raja';
}

ShopOrder _order({double delivery = 15, double tax = 0}) => ShopOrder(
  id: 'TF-0142',
  title: 'Wedding cards x200',
  customer: 'Harrish',
  stage: OrderStage.ready,
  subtotal: 340.10,
  delivery: delivery,
  tax: tax,
  created: DateTime.utc(2026, 12, 7, 9, 5),
);

/// Reads `a.b.c` from UBL JSON, where every element is a list.
Object? _at(Map<String, Object?> invoice, String path) {
  Object? node = invoice;
  for (final key in path.split('.')) {
    node = (node! as Map)[key];
    node = (node! as List).first;
  }
  return (node! as Map)['_'];
}

Map<String, Object?> _decode(ShopOrder order) {
  final root = jsonDecode(myInvoisJson(order)) as Map<String, dynamic>;
  return (root['Invoice'] as List).single as Map<String, dynamic>;
}

void main() {
  group('MyInvois export', () {
    test('carries the number, date, currency and totals', () {
      final invoice = _decode(_order());
      expect(_at(invoice, 'ID'), 'INV-2026-0142');
      expect(_at(invoice, 'IssueDate'), '2026-12-07');
      expect(_at(invoice, 'IssueTime'), '09:05:00Z');
      expect(_at(invoice, 'InvoiceTypeCode'), '01');
      expect(_at(invoice, 'DocumentCurrencyCode'), 'MYR');
      expect(_at(invoice, 'LegalMonetaryTotal.PayableAmount'), 355.1);
      expect(invoice['InvoiceLine'], hasLength(2));
    });

    test('line amounts and tax add up to the amount payable', () {
      final invoice = _decode(_order(tax: 20.40));
      final lines = invoice['InvoiceLine']! as List;
      final sum = lines.fold<double>(
        0,
        (total, line) =>
            total + (_at(line as Map<String, Object?>, 'LineExtensionAmount')! as num),
      );
      final tax = _at(invoice, 'TaxTotal.TaxAmount')! as num;
      expect(sum + tax, closeTo(_at(invoice, 'LegalMonetaryTotal.PayableAmount')! as num, 0.001));
    });

    test('records the buyer as general public and leaves the name out', () {
      final json = myInvoisJson(_order());
      expect(json, contains(kGeneralPublicTin));
      expect(json, isNot(contains('Harrish')));
      expect(json, contains('"TTX"'));
    });

    test('pickup orders have no delivery line', () {
      expect(_decode(_order(delivery: 0))['InvoiceLine'], hasLength(1));
    });
  });

  group('map', () {
    tearDown(() => locationService = DeviceLocationService());

    Future<void> useMyLocation(WidgetTester tester) async {
      await tester.tap(find.text('Use my location'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the distance to the shop after location is allowed', (tester) async {
      locationService = _FakeLocation();
      await pumpScreen(tester, const MapScreen(initial: FulfilmentChoice.pickup()));
      await useMyLocation(tester);
      expect(find.textContaining('km from the shop'), findsOneWidget);
    });

    testWidgets('fills the delivery address from the phone position', (tester) async {
      locationService = _FakeLocation();
      await pumpScreen(tester, const MapScreen(initial: FulfilmentChoice(delivery: true, address: '')));
      await useMyLocation(tester);
      expect(find.text('Taman Universiti, Parit Raja'), findsOneWidget);
    });

    testWidgets('explains a refused permission', (tester) async {
      locationService = _FakeLocation(denied: true);
      await pumpScreen(tester, const MapScreen(initial: FulfilmentChoice.pickup()));
      await useMyLocation(tester);
      expect(find.text('Location permission was not given.'), findsOneWidget);
      expect(find.textContaining('km from the shop'), findsNothing);
    });

    testWidgets('finds a typed address', (tester) async {
      locationService = _FakeLocation();
      await pumpScreen(tester, const MapScreen(initial: FulfilmentChoice(delivery: true, address: 'uthm')));
      await tester.tap(find.byTooltip('Find on map'));
      await tester.pumpAndSettle();
      expect(find.text('Jalan Universiti, Parit Raja'), findsOneWidget);
    });
  });
}
