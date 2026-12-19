import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/local_store.dart';
import '../data/repository.dart';
import '../models.dart';

/// Live shop data for the signed-in user, plus their cart.
class ShopState {
  const ShopState({
    this.orders = const [],
    this.products = const [],
    this.incidents = const [],
    this.receiptRefs = const {},
    this.cart = const [],
    this.deliveries = const [],
    this.vendorInvoices = const [],
    this.vendorAccounts = const [],
    this.ordersLoaded = false,
    this.productsLoaded = false,
    this.error,
  });

  final List<ShopOrder> orders;
  final List<Product> products;
  final List<Incident> incidents;
  final Set<String> receiptRefs;
  final List<CartItem> cart;
  final List<Delivery> deliveries;
  final List<VendorInvoice> vendorInvoices;
  final List<VendorAccount> vendorAccounts;
  final bool ordersLoaded;
  final bool productsLoaded;

  /// Last connection problem, for a message on screen.
  final String? error;

  bool get loaded => ordersLoaded && productsLoaded;
  double get cartTotal => cart.fold(0, (sum, item) => sum + item.total);

  /// The last seven days, oldest first; the last one is today.
  List<DateTime> get last7Days {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return [for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i))];
  }

  /// Money received on each of [last7Days].
  List<double> get weekSales {
    final days = last7Days;
    final totals = List<double>.filled(days.length, 0);
    for (final o in orders) {
      final paidAt = o.paidAt;
      if (!o.paid || paidAt == null) continue;
      final i = days.indexWhere((d) => _sameDay(d, paidAt));
      if (i >= 0) totals[i] += o.total;
    }
    return totals;
  }

  int get ordersToday => orders.where((o) => _sameDay(o.created, DateTime.now())).length;

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  ShopState copyWith({
    List<ShopOrder>? orders,
    List<Product>? products,
    List<Incident>? incidents,
    Set<String>? receiptRefs,
    List<CartItem>? cart,
    List<Delivery>? deliveries,
    List<VendorInvoice>? vendorInvoices,
    List<VendorAccount>? vendorAccounts,
    bool? ordersLoaded,
    bool? productsLoaded,
    String? error,
    bool clearError = false,
  }) => ShopState(
    orders: orders ?? this.orders,
    products: products ?? this.products,
    incidents: incidents ?? this.incidents,
    receiptRefs: receiptRefs ?? this.receiptRefs,
    cart: cart ?? this.cart,
    deliveries: deliveries ?? this.deliveries,
    vendorInvoices: vendorInvoices ?? this.vendorInvoices,
    vendorAccounts: vendorAccounts ?? this.vendorAccounts,
    ordersLoaded: ordersLoaded ?? this.ordersLoaded,
    productsLoaded: productsLoaded ?? this.productsLoaded,
    error: clearError ? null : (error ?? this.error),
  );
}

class ShopCubit extends Cubit<ShopState> {
  ShopCubit(this._repo, {LocalStore? store}) : _store = store ?? MemoryLocalStore(), super(const ShopState());

  final ShopRepository _repo;

  /// Keeps the cart on this phone, so closing the app does not lose it.
  final LocalStore _store;
  final _subs = <StreamSubscription<Object?>>[];

  /// Starts listening to the data the signed-in user may see.
  void connect() {
    _cancel();
    emit(ShopState(cart: _store.loadCart()));
    void listen<T>(Stream<T> stream, ShopState Function(T) apply) {
      _subs.add(
        stream.listen(
          (value) => emit(apply(value).copyWith(clearError: true)),
          onError: (Object e) => emit(state.copyWith(error: _message(e))),
        ),
      );
    }

    listen(_repo.watchOrders(), (v) => state.copyWith(orders: v, ordersLoaded: true));
    listen(_repo.watchProducts(), (v) => state.copyWith(products: v, productsLoaded: true));
    listen(_repo.watchIncidents(), (v) => state.copyWith(incidents: v));
    listen(_repo.watchReceiptRefs(), (v) => state.copyWith(receiptRefs: v));
    listen(_repo.watchDeliveries(), (v) => state.copyWith(deliveries: v));
    listen(_repo.watchVendorInvoices(), (v) => state.copyWith(vendorInvoices: v));
    listen(_repo.watchVendorAccounts(), (v) => state.copyWith(vendorAccounts: v));
  }

  /// Stops listening and forgets the previous user's data and cart.
  void disconnect() {
    _cancel();
    _store.saveCart(const []);
    emit(const ShopState());
  }

  void _cancel() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  static String _message(Object e) =>
      e is AppException ? e.message : 'Connection problem. Your changes will show when you are back online.';

  @override
  Future<void> close() {
    _cancel();
    return super.close();
  }

  // Orders. These throw AppException when the server refuses.

  Future<void> approveArtwork(String id) => _repo.approveArtwork(id);
  Future<void> advanceStage(ShopOrder order) => _repo.advanceOrder(order.id, from: order.stage);
  Future<void> markPaid(String id) => _repo.markPaid(id);

  /// Updates local state immediately after a server-side PayPal capture creates or updates [order].
  void acceptServerOrder(ShopOrder order, {bool clearCart = false}) {
    final nextCart = clearCart ? const <CartItem>[] : state.cart;
    emit(state.copyWith(cart: nextCart, orders: [order, ...state.orders.where((o) => o.id != order.id)]));
    if (clearCart) _store.saveCart(const []);
  }

  Future<ShopOrder> placeOrder({required double deliveryFee, String? paymentRef}) async {
    final order = await _repo.placeOrder(state.cart, deliveryFee: deliveryFee, paymentRef: paymentRef);
    // Show the new order straight away; the live stream confirms it shortly.
    emit(state.copyWith(cart: const [], orders: [order, ...state.orders.where((o) => o.id != order.id)]));
    _store.saveCart(const []);
    return order;
  }

  Future<ShopOrder> requestQuote({required String productId, required int qty, required bool lamination}) async {
    final order = await _repo.requestQuote(productId: productId, qty: qty, lamination: lamination);
    emit(state.copyWith(orders: [order, ...state.orders.where((o) => o.id != order.id)]));
    return order;
  }

  // Cart (kept on this phone).

  void addToCart(CartItem item) => _setCart([...state.cart, item]);

  void removeFromCart(int index) => _setCart([...state.cart]..removeAt(index));

  void _setCart(List<CartItem> cart) {
    emit(state.copyWith(cart: cart));
    _store.saveCart(cart);
  }

  // AI checks

  Future<void> addIncident({
    required String title,
    required String detail,
    String? orderId,
    required IncidentKind kind,
  }) => _repo.addIncident(title: title, detail: detail, orderId: orderId, kind: kind);

  Future<void> recordReceiptRef(String reference, {String? orderId}) =>
      _repo.recordReceiptRef(reference, orderId: orderId);

  // Products

  Future<void> saveProduct(Product product, {required bool isNew}) => _repo.saveProduct(product, isNew: isNew);

  // Vendor

  Future<void> confirmDelivery(String id) => _repo.confirmDelivery(id);
  Future<void> sendVendorInvoice(double amount) => _repo.sendVendorInvoice(amount);
  Future<void> requestVendorDetailsChange() => _repo.requestVendorDetailsChange();
  Future<void> confirmVendorDetails(String vendorId) => _repo.confirmVendorDetails(vendorId);
}
