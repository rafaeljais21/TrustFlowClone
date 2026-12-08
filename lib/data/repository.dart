import '../models.dart';

/// Error with a message that can be shown to the user as is.
class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SignUpResult {
  const SignUpResult({this.profile, this.needsEmailConfirmation = false});

  /// Set when the account is ready to use straight away.
  final UserProfile? profile;
  final bool needsEmailConfirmation;
}

abstract class AuthRepository {
  /// The signed-in user from a saved session, or null.
  Future<UserProfile?> restoreSession();

  Future<UserProfile> signIn({required String email, required String password});

  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
    required Role role,
  });

  Future<void> signOut();

  Future<void> setProPlan(bool pro);

  /// Reloads the signed-in profile from the server (e.g. after a PayPal
  /// subscription change). Returns null when signed out.
  Future<UserProfile?> refreshProfile();
}

/// Shop data. The watch* streams emit the current rows straight away and again
/// whenever they change. Rows the user may not see are filtered out by the
/// server, so a customer's incident stream is simply empty.
abstract class ShopRepository {
  Stream<List<ShopOrder>> watchOrders();
  Stream<List<Product>> watchProducts();
  Stream<List<Incident>> watchIncidents();
  Stream<Set<String>> watchReceiptRefs();
  Stream<List<Delivery>> watchDeliveries();
  Stream<List<VendorInvoice>> watchVendorInvoices();
  Stream<List<VendorAccount>> watchVendorAccounts();

  /// [paymentRef] is set when the order was paid online.
  Future<ShopOrder> placeOrder(List<CartItem> items, {required double deliveryFee, String? paymentRef});
  Future<ShopOrder> requestQuote({required String productId, required int qty, required bool lamination});
  Future<void> approveArtwork(String orderId);

  /// [from] is the stage the owner can see; the server refuses if it moved on.
  Future<void> advanceOrder(String orderId, {required OrderStage from});
  Future<void> markPaid(String orderId);

  Future<void> addIncident({
    required String title,
    required String detail,
    String? orderId,
    required IncidentKind kind,
  });
  Future<void> recordReceiptRef(String reference, {String? orderId});

  /// Adds the product when [isNew], otherwise updates it.
  Future<void> saveProduct(Product product, {required bool isNew});

  Future<void> confirmDelivery(String deliveryId);
  Future<void> sendVendorInvoice(double amount);
  Future<void> requestVendorDetailsChange();
  Future<void> confirmVendorDetails(String vendorId);
}
