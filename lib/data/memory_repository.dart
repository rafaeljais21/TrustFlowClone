import 'dart:async';

import '../models.dart';
import 'repository.dart';

/// A list of rows that streams its value to every listener.
class _Table<T> {
  _Table(this.value);

  T value;
  final _changes = StreamController<T>.broadcast();

  Stream<T> watch() => Stream.multi((listener) {
    listener.add(value);
    final sub = _changes.stream.listen(listener.add);
    listener.onCancel = sub.cancel;
  });

  void set(T next) {
    value = next;
    _changes.add(next);
  }
}

/// In-memory data with the same rules as the database. Used by the tests and
/// to run the app without a network connection.
class MemoryShopRepository implements ShopRepository {
  MemoryShopRepository({
    required List<ShopOrder> orders,
    required List<Product> products,
    List<Incident> incidents = const [],
    Set<String> receiptRefs = const {},
    List<Delivery> deliveries = const [],
    List<VendorInvoice> vendorInvoices = const [],
    List<VendorAccount> vendorAccounts = const [],
    this.customerName = 'Harrish Govind',
  }) : _orders = _Table(orders),
       _products = _Table(products),
       _incidents = _Table(incidents),
       _refs = _Table(receiptRefs),
       _deliveries = _Table(deliveries),
       _invoices = _Table(vendorInvoices),
       _accounts = _Table(vendorAccounts);

  factory MemoryShopRepository.demo() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime daysAgo(int d, [int hour = 11]) => today.subtract(Duration(days: d)).add(Duration(hours: hour));
    return MemoryShopRepository(
      orders: [
        ShopOrder(
          id: 'TF-0148',
          title: 'Business flyers A5 × 500',
          customer: 'Harrish Govind',
          stage: OrderStage.artwork,
          subtotal: 215,
          note: 'Artwork waiting for you',
          needsApproval: true,
          created: daysAgo(3),
        ),
        ShopOrder(
          id: 'TF-0142',
          title: 'Wedding invite cards × 200',
          customer: 'Harrish Govind',
          stage: OrderStage.printing,
          subtotal: 340,
          delivery: 15,
          tax: 25,
          note: 'Ready est. Thu, 26 Nov',
          paid: true,
          paymentRef: 'PAYID-SBX-4F21A9',
          paidAt: today.add(const Duration(hours: 9)),
          created: daysAgo(5),
        ),
        ShopOrder(
          id: 'TF-0139',
          title: 'Roll-up banner 85×200',
          customer: 'Harrish Govind',
          stage: OrderStage.ready,
          subtotal: 120,
          note: 'Pickup at shop · e-receipt ready',
          paid: true,
          paymentRef: 'PAYID-SBX-91C0DE',
          paidAt: daysAgo(6),
          created: daysAgo(7),
        ),
        ShopOrder(
          id: 'TF-0131',
          title: 'Business cards 300gsm × 500',
          customer: 'Harrish Govind',
          stage: OrderStage.done,
          subtotal: 125,
          note: 'Collected',
          paid: true,
          paymentRef: 'PAYID-SBX-77B210',
          paidAt: daysAgo(12),
          created: daysAgo(12),
        ),
        for (final (d, amount) in [(1, 720.0), (2, 760.0), (3, 900.0), (4, 540.0), (5, 780.0), (6, 620.0)])
          ShopOrder(
            id: 'TF-${(120 + d).toString().padLeft(4, '0')}',
            title: 'Walk-in print job',
            customer: 'Siti Aminah',
            stage: OrderStage.done,
            subtotal: amount,
            note: 'Collected',
            paid: true,
            paymentRef: 'COUNTER-$d',
            paidAt: daysAgo(d),
            created: daysAgo(d, 10),
          ),
      ],
      products: const [
        Product(id: 'p-bizcard', name: 'Business cards 300gsm', unitPrice: 0.25, stock: 1800, reorderAt: 300),
        Product(id: 'p-flyer', name: 'Business flyers A5', unitPrice: 0.43, stock: 40, reorderAt: 100),
        Product(
          id: 'p-banner',
          name: 'Roll-up banner 85×200',
          unitPrice: 120,
          stock: 3,
          reorderAt: 5,
          stockUnit: 'pcs',
        ),
        Product(id: 'p-wedding', name: 'Wedding card A6', unitPrice: 1.70, stock: 620, reorderAt: 100),
      ],
      incidents: [
        Incident(
          id: 'inc-1',
          title: 'Receipt reused',
          detail: 'Reference DN2611220931 appeared on an earlier receipt.',
          orderId: 'TF-0148',
          time: today.add(const Duration(hours: 10, minutes: 42)),
          kind: IncidentKind.receipt,
        ),
        Incident(
          id: 'inc-2',
          title: 'QR mismatch',
          detail: 'Scanned payee DN-7731-0042 is not the registered shop.',
          orderId: '',
          time: today.add(const Duration(hours: 9, minutes: 15)),
          kind: IncidentKind.qr,
        ),
      ],
      receiptRefs: const {'DN2611220931'},
      deliveries: [
        Delivery(id: 'D-031', description: '10 reams A4 300gsm', dueOn: today),
        Delivery(id: 'D-030', description: '4 rolls banner vinyl', dueOn: daysAgo(3), confirmed: true),
      ],
      vendorInvoices: const [
        VendorInvoice(id: 'INV-V-0021', amount: 640, status: 'Validated'),
        VendorInvoice(id: 'INV-V-0020', amount: 1120, status: 'Paid'),
      ],
      vendorAccounts: const [VendorAccount(vendorId: 'vendor-1', companyName: 'Paper Supplies Sdn Bhd')],
    );
  }

  final String customerName;
  final _Table<List<ShopOrder>> _orders;
  final _Table<List<Product>> _products;
  final _Table<List<Incident>> _incidents;
  final _Table<Set<String>> _refs;
  final _Table<List<Delivery>> _deliveries;
  final _Table<List<VendorInvoice>> _invoices;
  final _Table<List<VendorAccount>> _accounts;
  int _nextOrderNo = 152;

  @override
  Stream<List<ShopOrder>> watchOrders() => _orders.watch();
  @override
  Stream<List<Product>> watchProducts() => _products.watch();
  @override
  Stream<List<Incident>> watchIncidents() => _incidents.watch();
  @override
  Stream<Set<String>> watchReceiptRefs() => _refs.watch();
  @override
  Stream<List<Delivery>> watchDeliveries() => _deliveries.watch();
  @override
  Stream<List<VendorInvoice>> watchVendorInvoices() => _invoices.watch();
  @override
  Stream<List<VendorAccount>> watchVendorAccounts() => _accounts.watch();

  Product _productById(String id) => _products.value.firstWhere(
    (p) => p.id == id,
    orElse: () => throw const AppException('This product is no longer sold.'),
  );

  ShopOrder _orderById(String id) =>
      _orders.value.firstWhere((o) => o.id == id, orElse: () => throw const AppException('Order not found.'));

  void _replaceOrder(ShopOrder order) => _orders.set([for (final o in _orders.value) o.id == order.id ? order : o]);

  ShopOrder _newOrder({
    required String title,
    required double subtotal,
    double delivery = 0,
    String? paymentRef,
    required String note,
  }) {
    final now = DateTime.now();
    final order = ShopOrder(
      id: 'TF-${(_nextOrderNo++).toString().padLeft(4, '0')}',
      title: title,
      customer: customerName,
      stage: OrderStage.pending,
      subtotal: double.parse(subtotal.toStringAsFixed(2)),
      delivery: delivery,
      note: note,
      paymentRef: paymentRef,
      created: now,
    );
    _orders.set([order, ..._orders.value]);
    return order;
  }

  @override
  Future<ShopOrder> placeOrder(List<CartItem> items, {required double deliveryFee, String? paymentRef}) async {
    if (items.isEmpty) throw const AppException('Cart is empty');
    var subtotal = 0.0;
    for (final i in items) {
      final p = _productById(i.productId);
      subtotal += i.qty * (p.unitPrice + (i.lamination ? kLaminationPerPiece : 0));
    }
    final title = items.length == 1
        ? '${_productById(items.first.productId).name} × ${items.first.qty}'
        : '${items.length} print items';
    return _newOrder(
      title: title,
      subtotal: subtotal,
      delivery: deliveryFee,
      paymentRef: paymentRef,
      note: paymentRef == null ? 'Pay at shop on pickup' : 'Paid online · shop is confirming',
    );
  }

  @override
  Future<ShopOrder> requestQuote({required String productId, required int qty, required bool lamination}) async {
    final p = _productById(productId);
    return _newOrder(
      title: '${p.name} × $qty',
      subtotal: qty * (p.unitPrice + (lamination ? kLaminationPerPiece : 0)),
      note: 'Quote requested · shop will reply',
    );
  }

  @override
  Future<void> approveArtwork(String orderId) async {
    final o = _orderById(orderId);
    if (o.stage != OrderStage.artwork || !o.needsApproval) {
      throw const AppException('This order is not waiting for your approval');
    }
    _replaceOrder(
      o.copyWith(stage: OrderStage.printing, needsApproval: false, note: 'Artwork approved · printing next'),
    );
  }

  @override
  Future<void> advanceOrder(String orderId, {required OrderStage from}) async {
    final o = _orderById(orderId);
    if (o.stage != from || o.needsApproval || o.stage == OrderStage.done) {
      throw const AppException(
        'This order was already updated by someone else. The screen now shows its latest stage.',
      );
    }
    final next = OrderStage.values[o.stage.index + 1];
    if (next == OrderStage.done && !o.paid) {
      throw const AppException('Confirm the payment before handing this order over.');
    }
    _replaceOrder(o.copyWith(stage: next, needsApproval: next == OrderStage.artwork, note: stageNote(next)));
  }

  @override
  Future<void> markPaid(String orderId) async {
    final o = _orderById(orderId);
    if (o.paid) return;
    _replaceOrder(
      o.copyWith(
        paid: true,
        paidAt: DateTime.now(),
        note: o.paymentRef != null ? 'Paid online · confirmed' : 'Paid at counter · checked',
      ),
    );
  }

  @override
  Future<void> addIncident({
    required String title,
    required String detail,
    String? orderId,
    required IncidentKind kind,
  }) async {
    final incident = Incident(
      id: 'inc-${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      detail: detail,
      orderId: orderId ?? '',
      time: DateTime.now(),
      kind: kind,
    );
    _incidents.set([incident, ..._incidents.value]);
  }

  @override
  Future<void> recordReceiptRef(String reference, {String? orderId}) async => _refs.set({..._refs.value, reference});

  @override
  Future<void> saveProduct(Product product, {required bool isNew}) async {
    final saved = isNew
        ? Product(
            id: 'p-${DateTime.now().microsecondsSinceEpoch}',
            name: product.name,
            unitPrice: product.unitPrice,
            stock: product.stock,
            reorderAt: product.reorderAt,
            stockUnit: product.stockUnit,
          )
        : product;
    final list = [
      for (final p in _products.value)
        if (p.id != saved.id) p,
      saved,
    ]..sort((a, b) => a.name.compareTo(b.name));
    _products.set(list);
  }

  @override
  Future<void> confirmDelivery(String deliveryId) async =>
      _deliveries.set([for (final d in _deliveries.value) d.id == deliveryId ? d.confirm() : d]);

  @override
  Future<void> sendVendorInvoice(double amount) async {
    final last = _invoices.value.map((i) => int.parse(i.id.split('-').last)).fold(21, (a, b) => a > b ? a : b);
    final invoice = VendorInvoice(id: 'INV-V-${(last + 1).toString().padLeft(4, '0')}', amount: amount, status: 'Sent');
    _invoices.set([invoice, ..._invoices.value]);
  }

  @override
  Future<void> requestVendorDetailsChange() async => _accounts.set([
    for (final a in _accounts.value)
      VendorAccount(vendorId: a.vendorId, companyName: a.companyName, detailsPending: true),
  ]);

  @override
  Future<void> confirmVendorDetails(String vendorId) async => _accounts.set([
    for (final a in _accounts.value)
      a.vendorId == vendorId ? VendorAccount(vendorId: a.vendorId, companyName: a.companyName) : a,
  ]);
}

/// Local accounts that match the seeded Supabase demo accounts.
class MemoryAuthRepository implements AuthRepository {
  MemoryAuthRepository({this.password = 'TrustFlow2026!'});

  final String password;
  UserProfile? _current;

  static const _accounts = {
    'harrish@example.com': UserProfile(
      id: 'u-harrish',
      name: 'Harrish Govind',
      email: 'harrish@example.com',
      role: Role.customer,
    ),
    'owner@trustflow.test': UserProfile(
      id: 'u-owner',
      name: 'Kedai Cetak Maju',
      email: 'owner@trustflow.test',
      role: Role.owner,
    ),
    'vendor@papersupplies.test': UserProfile(
      id: 'vendor-1',
      name: 'Paper Supplies Sdn Bhd',
      email: 'vendor@papersupplies.test',
      role: Role.vendor,
    ),
  };

  @override
  Future<UserProfile?> restoreSession() async => _current;

  @override
  Future<UserProfile> signIn({required String email, required String password}) async {
    final account = _accounts[email.trim().toLowerCase()];
    if (account == null || password != this.password) throw const AppException('Wrong email or password.');
    return _current = account;
  }

  @override
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
    required Role role,
  }) async {
    // Only the registered shop can be an owner, as on the server.
    final granted = role == Role.owner ? Role.customer : role;
    _current = UserProfile(id: 'u-${email.hashCode}', name: name, email: email, role: granted);
    return SignUpResult(profile: _current);
  }

  @override
  Future<void> signOut() async => _current = null;

  @override
  Future<void> setProPlan(bool pro) async => _current = _current?.copyWith(proPlan: pro);

  @override
  Future<UserProfile?> refreshProfile() async => _current;
}

String stageNote(OrderStage stage) => switch (stage) {
  OrderStage.pending => 'Order received',
  OrderStage.artwork => 'Artwork waiting for approval',
  OrderStage.printing => 'Printing in progress',
  OrderStage.ready => 'Ready for pickup',
  OrderStage.done => 'Collected',
};
