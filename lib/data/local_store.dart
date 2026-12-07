import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';

/// Small things kept on this phone between launches: display settings, the
/// fingerprint-lock choice and the cart. Orders live on the server.
abstract class LocalStore {
  bool getBool(String key);
  Future<void> setBool(String key, bool value);

  List<CartItem> loadCart();
  Future<void> saveCart(List<CartItem> cart);
}

/// Keys for [LocalStore.getBool].
abstract final class Prefs {
  static const darkMode = 'dark_mode';
  static const largeText = 'large_text';
  static const highContrast = 'high_contrast';
  static const malay = 'malay';
  static const biometricLock = 'biometric_lock';
}

class PrefsLocalStore implements LocalStore {
  PrefsLocalStore(this._prefs);

  static Future<PrefsLocalStore> open() async => PrefsLocalStore(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;
  static const _cartKey = 'cart';

  @override
  bool getBool(String key) => _prefs.getBool(key) ?? false;

  @override
  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);

  @override
  List<CartItem> loadCart() {
    final raw = _prefs.getString(_cartKey);
    if (raw == null) return const [];
    try {
      return [for (final m in jsonDecode(raw) as List<dynamic>) cartItemFromJson(m as Map<String, dynamic>)];
    } catch (_) {
      return const []; // An old or damaged cart is dropped, not a crash.
    }
  }

  @override
  Future<void> saveCart(List<CartItem> cart) => cart.isEmpty
      ? _prefs.remove(_cartKey)
      : _prefs.setString(_cartKey, jsonEncode([for (final c in cart) cartItemToJson(c)]));
}

/// Keeps nothing between launches. Used by tests.
class MemoryLocalStore implements LocalStore {
  final _bools = <String, bool>{};
  List<CartItem> _cart = const [];

  @override
  bool getBool(String key) => _bools[key] ?? false;

  @override
  Future<void> setBool(String key, bool value) async => _bools[key] = value;

  @override
  List<CartItem> loadCart() => _cart;

  @override
  Future<void> saveCart(List<CartItem> cart) async => _cart = cart;
}

Map<String, Object> cartItemToJson(CartItem c) => {
  'productId': c.productId,
  'name': c.name,
  'spec': c.spec,
  'qty': c.qty,
  'unitPrice': c.unitPrice,
  'lamination': c.lamination,
};

CartItem cartItemFromJson(Map<String, dynamic> m) => CartItem(
  productId: m['productId'] as String,
  name: m['name'] as String,
  spec: m['spec'] as String,
  qty: (m['qty'] as num).toInt(),
  unitPrice: (m['unitPrice'] as num).toDouble(),
  lamination: m['lamination'] as bool? ?? false,
);
