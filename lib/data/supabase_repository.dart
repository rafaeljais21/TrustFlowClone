import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../platform_env.dart';
import 'repository.dart';

/// Runs [action] and turns Supabase and network errors into [AppException].
Future<T> _run<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on AuthException catch (e) {
    throw AppException(_authMessage(e));
  } on PostgrestException catch (e) {
    throw AppException(e.message);
  } on TimeoutException {
    throw const AppException('The server took too long to answer. Please try again.');
  } on Object catch (e) {
    if (isSocketException(e)) {
      throw const AppException('No internet connection. Check your connection and try again.');
    }
    rethrow;
  }
}

String _authMessage(AuthException e) {
  final m = e.message.toLowerCase();
  if (m.contains('invalid login')) return 'Wrong email or password.';
  if (m.contains('email not confirmed')) return 'Please confirm your email first. Check your inbox.';
  if (m.contains('already registered')) return 'An account with this email already exists. Sign in instead.';
  return e.message;
}

Role _role(String? value) => Role.values.firstWhere((r) => r.name == value, orElse: () => Role.customer);

double _num(Object? v) => (v as num?)?.toDouble() ?? 0;

DateTime _time(Object? v) => DateTime.parse(v as String).toLocal();

ShopOrder shopOrderFromMap(Map<String, dynamic> m) => ShopOrder(
  id: m['id'] as String,
  title: m['title'] as String,
  customer: m['customer_name'] as String,
  stage: OrderStage.values.byName(m['stage'] as String),
  subtotal: _num(m['subtotal']),
  delivery: _num(m['delivery']),
  tax: _num(m['tax']),
  note: m['note'] as String? ?? '',
  needsApproval: m['needs_approval'] as bool? ?? false,
  paid: m['paid'] as bool? ?? false,
  paymentRef: m['payment_ref'] as String?,
  paidAt: m['paid_at'] == null ? null : _time(m['paid_at']),
  created: _time(m['created_at']),
);

Product _product(Map<String, dynamic> m) => Product(
  id: m['id'] as String,
  name: m['name'] as String,
  unitPrice: _num(m['unit_price']),
  stock: m['stock'] as int,
  reorderAt: m['reorder_at'] as int,
  stockUnit: m['stock_unit'] as String? ?? 'sheets',
);

Incident _incident(Map<String, dynamic> m) => Incident(
  id: m['id'] as String,
  title: m['title'] as String,
  detail: m['detail'] as String? ?? '',
  orderId: m['order_id'] as String? ?? '',
  time: _time(m['created_at']),
  kind: m['kind'] == 'qr' ? IncidentKind.qr : IncidentKind.receipt,
);

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  Future<UserProfile> _loadProfile(User user) async {
    final row = await _client.from('profiles').select().eq('id', user.id).single();
    final isPro = row['plan'] == 'pro';
    return UserProfile(
      id: user.id,
      name: row['full_name'] as String? ?? '',
      email: user.email ?? '',
      role: _role(row['role'] as String?),
      proPlan: isPro,
      paypalSubscriptionId: row['paypal_subscription_id'] as String?,
      subscriptionStatus: row['subscription_status'] as String? ?? (isPro ? 'active' : 'none'),
    );
  }

  @override
  Future<UserProfile?> restoreSession() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      return await _run(() => _loadProfile(user));
    } on AppException {
      // Session is stale or the profile is gone: start from the login screen.
      await _client.auth.signOut();
      return null;
    }
  }

  @override
  Future<UserProfile> signIn({required String email, required String password}) => _run(() async {
    final res = await _client.auth.signInWithPassword(email: email.trim(), password: password);
    return _loadProfile(res.user!);
  });

  @override
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
    required Role role,
  }) => _run(() async {
    final res = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': name.trim(), 'role': role.name},
    );
    if (res.session == null || res.user == null) {
      return const SignUpResult(needsEmailConfirmation: true);
    }
    return SignUpResult(profile: await _loadProfile(res.user!));
  });

  @override
  Future<void> signOut() => _run(() => _client.auth.signOut());

  @override
  Future<void> setProPlan(bool pro) => _run(() async {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AppException('Please sign in again.');
    await _client.from('profiles').update({'plan': pro ? 'pro' : 'free'}).eq('id', id);
  });

  @override
  Future<UserProfile?> refreshProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    return _run(() => _loadProfile(user));
  }
}

class SupabaseShopRepository implements ShopRepository {
  SupabaseShopRepository(this._client);

  final SupabaseClient _client;

  Stream<List<T>> _watch<T>(
    String table,
    T Function(Map<String, dynamic>) map, {
    List<String> key = const ['id'],
    String? orderBy,
  }) {
    final stream = _client.from(table).stream(primaryKey: key);
    final rows = orderBy == null ? stream : stream.order(orderBy, ascending: false);
    return rows.map((list) => list.map(map).toList());
  }

  @override
  Stream<List<ShopOrder>> watchOrders() => _watch('orders', shopOrderFromMap, orderBy: 'created_at');

  @override
  Stream<List<Product>> watchProducts() =>
      _watch('products', _product).map((list) => list..sort((a, b) => a.name.compareTo(b.name)));

  @override
  Stream<List<Incident>> watchIncidents() => _watch('incidents', _incident, orderBy: 'created_at');

  @override
  Stream<Set<String>> watchReceiptRefs() =>
      _watch('receipt_refs', (m) => m['reference'] as String, key: ['reference']).map((list) => list.toSet());

  @override
  Stream<List<Delivery>> watchDeliveries() => _watch(
    'deliveries',
    (m) => Delivery(
      id: m['id'] as String,
      description: m['description'] as String,
      dueOn: DateTime.parse(m['due_on'] as String),
      confirmed: m['confirmed'] as bool? ?? false,
    ),
    orderBy: 'due_on',
  );

  @override
  Stream<List<VendorInvoice>> watchVendorInvoices() => _watch(
    'vendor_invoices',
    (m) => VendorInvoice(id: m['id'] as String, amount: _num(m['amount']), status: m['status'] as String),
    orderBy: 'created_at',
  );

  @override
  Stream<List<VendorAccount>> watchVendorAccounts() => _watch(
    'vendor_accounts',
    (m) => VendorAccount(
      vendorId: m['vendor_id'] as String,
      companyName: m['company_name'] as String,
      detailsPending: m['details_pending'] as bool? ?? false,
    ),
    key: ['vendor_id'],
  );

  Future<void> _rpc(String fn, [Map<String, dynamic>? params]) => _run(() => _client.rpc(fn, params: params));

  @override
  Future<ShopOrder> placeOrder(List<CartItem> items, {required double deliveryFee, String? paymentRef}) =>
      _run(() async {
        final row = await _client.rpc(
          'place_order',
          params: {
            'p_items': [
              for (final i in items) {'product_id': i.productId, 'qty': i.qty, 'lamination': i.lamination},
            ],
            'p_delivery': deliveryFee,
            'p_payment_ref': paymentRef,
          },
        );
        return shopOrderFromMap(Map<String, dynamic>.from(row as Map));
      });

  @override
  Future<ShopOrder> requestQuote({required String productId, required int qty, required bool lamination}) =>
      _run(() async {
        final row = await _client.rpc(
          'request_quote',
          params: {'p_product_id': productId, 'p_qty': qty, 'p_lamination': lamination},
        );
        return shopOrderFromMap(Map<String, dynamic>.from(row as Map));
      });

  @override
  Future<void> approveArtwork(String orderId) => _rpc('approve_artwork', {'p_order_id': orderId});

  @override
  Future<void> advanceOrder(String orderId, {required OrderStage from}) =>
      _rpc('advance_order', {'p_order_id': orderId, 'p_from_stage': from.name});

  @override
  Future<void> markPaid(String orderId) => _rpc('mark_order_paid', {'p_order_id': orderId});

  @override
  Future<void> addIncident({
    required String title,
    required String detail,
    String? orderId,
    required IncidentKind kind,
  }) => _run(
    () => _client.from('incidents').insert({
      'title': title,
      'detail': detail,
      'order_id': (orderId == null || orderId.isEmpty) ? null : orderId,
      'kind': kind.name,
    }),
  );

  @override
  Future<void> recordReceiptRef(String reference, {String? orderId}) => _run(
    () => _client
        .from('receipt_refs')
        .upsert({'reference': reference, 'order_id': orderId}, onConflict: 'reference', ignoreDuplicates: true),
  );

  @override
  Future<void> saveProduct(Product product, {required bool isNew}) => _run(() async {
    final values = {
      'name': product.name,
      'unit_price': product.unitPrice,
      'stock': product.stock,
      'reorder_at': product.reorderAt,
      'stock_unit': product.stockUnit,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (isNew) {
      await _client.from('products').insert(values);
    } else {
      await _client.from('products').update(values).eq('id', product.id);
    }
  });

  @override
  Future<void> confirmDelivery(String deliveryId) => _rpc('confirm_delivery', {'p_delivery_id': deliveryId});

  @override
  Future<void> sendVendorInvoice(double amount) =>
      _run(() => _client.from('vendor_invoices').insert({'amount': amount}));

  @override
  Future<void> requestVendorDetailsChange() => _rpc('request_vendor_details_change');

  @override
  Future<void> confirmVendorDetails(String vendorId) => _rpc('confirm_vendor_details', {'p_vendor_id': vendorId});
}
