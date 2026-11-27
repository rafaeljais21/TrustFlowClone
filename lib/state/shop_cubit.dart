import 'package:flutter_bloc/flutter_bloc.dart';

import '../models.dart';

/// Everything the shop, its customers and its vendor share. In the final
/// build this state is loaded from Firestore and cached in Hive.
class ShopState {
  const ShopState({
    required this.orders,
    required this.products,
    required this.incidents,
    required this.cart,
    required this.deliveries,
    required this.vendorInvoices,
    required this.seenReceiptRefs,
    required this.weekSales,
    this.ordersToday = 0,
    this.vendorDetailsPending = false,
    this.nextOrderNo = 152,
  });

  final List<ShopOrder> orders;
  final List<Product> products;
  final List<Incident> incidents;
  final List<CartItem> cart;
  final List<Delivery> deliveries;
  final List<VendorInvoice> vendorInvoices;
  final Set<String> seenReceiptRefs;

  /// Sales for the last seven days, Monday first; the last entry is today.
  final List<double> weekSales;
  final int ordersToday;

  /// True while a vendor's changed bank details wait for the owner.
  final bool vendorDetailsPending;
  final int nextOrderNo;

  double get cartTotal => cart.fold(0, (sum, item) => sum + item.total);

  factory ShopState.demo() {
    final now = DateTime.now();
    DateTime at(int h, int m) => DateTime(now.year, now.month, now.day, h, m);
    return ShopState(
      orders: [
        ShopOrder(
          id: 'TF-0142',
          title: 'Wedding invite cards × 200',
          customer: 'Siti Aminah',
          stage: OrderStage.printing,
          subtotal: 340,
          delivery: 15,
          tax: 25,
          note: 'Ready est. Thu, 26 Nov',
          paid: true,
          paymentRef: 'PAYID-SBX-4F21A9',
          created: DateTime(2026, 11, 22),
        ),
        ShopOrder(
          id: 'TF-0148',
          title: 'Business flyers A5 × 500',
          customer: 'Harrish Govind',
          stage: OrderStage.artwork,
          subtotal: 215,
          note: 'Artwork waiting for you',
          needsApproval: true,
          created: DateTime(2026, 11, 24),
        ),
        ShopOrder(
          id: 'TF-0139',
          title: 'Roll-up banner 85×200',
          customer: 'Ahmad Rafael',
          stage: OrderStage.ready,
          subtotal: 120,
          note: 'Pickup at shop · e-receipt ready',
          paid: true,
          paymentRef: 'PAYID-SBX-91C0DE',
          created: DateTime(2026, 11, 20),
        ),
        ShopOrder(
          id: 'TF-0131',
          title: 'Business cards 300gsm × 500',
          customer: 'Nur Ashathirah',
          stage: OrderStage.done,
          subtotal: 125,
          note: 'Collected 18 Nov',
          paid: true,
          paymentRef: 'PAYID-SBX-77B210',
          created: DateTime(2026, 11, 15),
        ),
      ],
      products: const [
        Product(id: 'p-flyer', name: 'Business flyers A5', unitPrice: 0.43, stock: 40, reorderAt: 100),
        Product(id: 'p-wedding', name: 'Wedding card A6', unitPrice: 1.70, stock: 620, reorderAt: 100),
        Product(
          id: 'p-banner',
          name: 'Roll-up banner 85×200',
          unitPrice: 120,
          stock: 3,
          reorderAt: 5,
          stockUnit: 'pcs',
        ),
        Product(id: 'p-bizcard', name: 'Business cards 300gsm', unitPrice: 0.25, stock: 1800, reorderAt: 300),
      ],
      incidents: [
        Incident(
          id: 'inc-1',
          title: 'Receipt reused',
          detail: 'Reference DN2611220931 appeared on an earlier receipt.',
          orderId: 'TF-0148',
          time: at(10, 42),
          kind: IncidentKind.receipt,
        ),
        Incident(
          id: 'inc-2',
          title: 'QR mismatch',
          detail: 'Scanned payee DN-7731-0042 is not the registered shop.',
          orderId: 'TF-0151',
          time: at(9, 15),
          kind: IncidentKind.qr,
        ),
      ],
      cart: const [],
      deliveries: const [
        Delivery(id: 'D-031', description: '10 reams A4 300gsm', date: 'Today'),
        Delivery(id: 'D-030', description: '4 rolls banner vinyl', date: '24 Nov', confirmed: true),
      ],
      vendorInvoices: const [
        VendorInvoice(id: 'INV-V-0021', amount: 640, status: 'Validated'),
        VendorInvoice(id: 'INV-V-0020', amount: 1120, status: 'Paid'),
      ],
      seenReceiptRefs: const {'DN2611220931'},
      weekSales: const [620, 780, 540, 900, 760, 720, 1240],
      ordersToday: 14,
    );
  }

  ShopState copyWith({
    List<ShopOrder>? orders,
    List<Product>? products,
    List<Incident>? incidents,
    List<CartItem>? cart,
    List<Delivery>? deliveries,
    List<VendorInvoice>? vendorInvoices,
    Set<String>? seenReceiptRefs,
    List<double>? weekSales,
    int? ordersToday,
    bool? vendorDetailsPending,
    int? nextOrderNo,
  }) => ShopState(
    orders: orders ?? this.orders,
    products: products ?? this.products,
    incidents: incidents ?? this.incidents,
    cart: cart ?? this.cart,
    deliveries: deliveries ?? this.deliveries,
    vendorInvoices: vendorInvoices ?? this.vendorInvoices,
    seenReceiptRefs: seenReceiptRefs ?? this.seenReceiptRefs,
    weekSales: weekSales ?? this.weekSales,
    ordersToday: ordersToday ?? this.ordersToday,
    vendorDetailsPending: vendorDetailsPending ?? this.vendorDetailsPending,
    nextOrderNo: nextOrderNo ?? this.nextOrderNo,
  );
}

class ShopCubit extends Cubit<ShopState> {
  ShopCubit() : super(ShopState.demo());

  // Orders

  void approveArtwork(String id) => _updateOrder(
    id,
    (o) => o.copyWith(stage: OrderStage.printing, needsApproval: false, note: 'Artwork approved · printing next'),
  );

  /// Owner's one-tap status update.
  void advanceStage(String id) => _updateOrder(id, (o) {
    final next = OrderStage.values[(o.stage.index + 1).clamp(0, OrderStage.values.length - 1)];
    return o.copyWith(stage: next, needsApproval: next == OrderStage.artwork, note: _noteFor(next));
  });

  void markPaid(String id) {
    final order = state.orders.firstWhere((o) => o.id == id);
    if (order.paid) return;
    _updateOrder(id, (o) => o.copyWith(paid: true, note: 'Paid at counter · checked'));
    emit(state.copyWith(weekSales: _addToToday(order.total)));
  }

  ShopOrder placeOrder({
    required String customer,
    required double deliveryFee,
    required bool paid,
    String? paymentRef,
  }) {
    final cart = state.cart;
    final title = cart.length == 1 ? '${cart.first.name} × ${cart.first.qty}' : '${cart.length} print items';
    final order = ShopOrder(
      id: _orderId(state.nextOrderNo),
      title: title,
      customer: customer,
      stage: OrderStage.pending,
      subtotal: state.cartTotal,
      delivery: deliveryFee,
      note: paid ? 'Paid · shop will send artwork' : 'Pay at shop on pickup',
      paid: paid,
      paymentRef: paymentRef,
      created: DateTime.now(),
    );
    emit(
      state.copyWith(
        orders: [order, ...state.orders],
        cart: const [],
        weekSales: paid ? _addToToday(order.total) : null,
        ordersToday: state.ordersToday + 1,
        nextOrderNo: state.nextOrderNo + 1,
      ),
    );
    return order;
  }

  ShopOrder requestQuote({required String title, required double estimate, required String customer}) {
    final order = ShopOrder(
      id: _orderId(state.nextOrderNo),
      title: title,
      customer: customer,
      stage: OrderStage.pending,
      subtotal: estimate,
      note: 'Quote requested · shop will reply',
      created: DateTime.now(),
    );
    emit(
      state.copyWith(
        orders: [order, ...state.orders],
        ordersToday: state.ordersToday + 1,
        nextOrderNo: state.nextOrderNo + 1,
      ),
    );
    return order;
  }

  // Cart

  void addToCart(CartItem item) => emit(state.copyWith(cart: [...state.cart, item]));

  void removeFromCart(int index) => emit(state.copyWith(cart: [...state.cart]..removeAt(index)));

  // AI checks

  void addIncident({
    required String title,
    required String detail,
    required String orderId,
    required IncidentKind kind,
  }) {
    final incident = Incident(
      id: 'inc-${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      detail: detail,
      orderId: orderId,
      time: DateTime.now(),
      kind: kind,
    );
    emit(state.copyWith(incidents: [incident, ...state.incidents]));
  }

  void recordReceiptRef(String reference) =>
      emit(state.copyWith(seenReceiptRefs: {...state.seenReceiptRefs, reference}));

  // Products

  void upsertProduct(Product product) {
    final list = [...state.products];
    final i = list.indexWhere((p) => p.id == product.id);
    i >= 0 ? list[i] = product : list.add(product);
    emit(state.copyWith(products: list));
  }

  // Vendor

  void confirmDelivery(String id) =>
      emit(state.copyWith(deliveries: [for (final d in state.deliveries) d.id == id ? d.confirm() : d]));

  void sendVendorInvoice(double amount) {
    final last = state.vendorInvoices.map((i) => int.parse(i.id.split('-').last)).fold(0, (a, b) => a > b ? a : b);
    final no = last + 1;
    final invoice = VendorInvoice(id: 'INV-V-${no.toString().padLeft(4, '0')}', amount: amount, status: 'Sent');
    emit(state.copyWith(vendorInvoices: [invoice, ...state.vendorInvoices]));
  }

  void requestVendorDetailsChange() => emit(state.copyWith(vendorDetailsPending: true));

  void confirmVendorDetails() => emit(state.copyWith(vendorDetailsPending: false));

  // helpers

  void _updateOrder(String id, ShopOrder Function(ShopOrder) change) =>
      emit(state.copyWith(orders: [for (final o in state.orders) o.id == id ? change(o) : o]));

  List<double> _addToToday(double amount) => [...state.weekSales]..last += amount;

  static String _orderId(int no) => 'TF-${no.toString().padLeft(4, '0')}';

  static String _noteFor(OrderStage stage) => switch (stage) {
    OrderStage.pending => 'Order received',
    OrderStage.artwork => 'Artwork waiting for approval',
    OrderStage.printing => 'Printing in progress',
    OrderStage.ready => 'Ready for pickup',
    OrderStage.done => 'Collected',
  };
}
