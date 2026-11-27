/// Data models shared by every role. These mirror the Firestore collections
/// planned in the proposal (users, products, orders, documents, incidents).
library;

enum Role { customer, owner, vendor }

enum OrderStage { pending, artwork, printing, ready, done }

extension OrderStageLabel on OrderStage {
  String get label => switch (this) {
    OrderStage.pending => 'Pending',
    OrderStage.artwork => 'Artwork',
    OrderStage.printing => 'Printing',
    OrderStage.ready => 'Ready',
    OrderStage.done => 'Done',
  };
}

class ShopOrder {
  const ShopOrder({
    required this.id,
    required this.title,
    required this.customer,
    required this.stage,
    required this.subtotal,
    required this.created,
    this.delivery = 0,
    this.tax = 0,
    this.note = '',
    this.needsApproval = false,
    this.paid = false,
    this.paymentRef,
    this.shop = 'Kedai Cetak Maju',
  });

  final String id;
  final String title;
  final String customer;
  final String shop;
  final OrderStage stage;
  final double subtotal;
  final double delivery;
  final double tax;
  final String note;
  final bool needsApproval;
  final bool paid;
  final String? paymentRef;
  final DateTime created;

  double get total => subtotal + delivery + tax;
  bool get isActive => stage.index < OrderStage.ready.index;

  ShopOrder copyWith({OrderStage? stage, bool? needsApproval, String? note, bool? paid, String? paymentRef}) =>
      ShopOrder(
        id: id,
        title: title,
        customer: customer,
        shop: shop,
        stage: stage ?? this.stage,
        subtotal: subtotal,
        delivery: delivery,
        tax: tax,
        note: note ?? this.note,
        needsApproval: needsApproval ?? this.needsApproval,
        paid: paid ?? this.paid,
        paymentRef: paymentRef ?? this.paymentRef,
        created: created,
      );
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.unitPrice,
    required this.stock,
    required this.reorderAt,
    this.stockUnit = 'sheets',
  });

  final String id;
  final String name;
  final double unitPrice;
  final int stock;
  final int reorderAt;
  final String stockUnit;

  bool get isLow => stock < reorderAt;

  Product copyWith({String? name, double? unitPrice, int? stock, int? reorderAt}) => Product(
    id: id,
    name: name ?? this.name,
    unitPrice: unitPrice ?? this.unitPrice,
    stock: stock ?? this.stock,
    reorderAt: reorderAt ?? this.reorderAt,
    stockUnit: stockUnit,
  );
}

enum IncidentKind { receipt, qr }

class Incident {
  const Incident({
    required this.id,
    required this.title,
    required this.detail,
    required this.orderId,
    required this.time,
    required this.kind,
  });

  final String id;
  final String title;
  final String detail;
  final String orderId;
  final DateTime time;
  final IncidentKind kind;
}

class CartItem {
  const CartItem({required this.name, required this.spec, required this.qty, required this.unitPrice});

  final String name;
  final String spec;
  final int qty;
  final double unitPrice;

  double get total => qty * unitPrice;
}

class Delivery {
  const Delivery({required this.id, required this.description, required this.date, this.confirmed = false});

  final String id;
  final String description;
  final String date;
  final bool confirmed;

  Delivery confirm() => Delivery(id: id, description: description, date: date, confirmed: true);
}

class VendorInvoice {
  const VendorInvoice({required this.id, required this.amount, required this.status});

  final String id;
  final double amount;
  final String status;
}

class Merchant {
  const Merchant({required this.name, required this.payeeId, required this.code, required this.area});

  final String name;
  final String payeeId;
  final String code;
  final String area;
}

/// The pilot shop, as registered by its owner.
const kShop = Merchant(
  name: 'Kedai Cetak Maju Sdn Bhd',
  payeeId: 'DN-6012-8843',
  code: 'KCM-PR-001',
  area: 'Parit Raja, Batu Pahat',
);

final _thousands = RegExp(r'\B(?=(\d{3})+(?!\d))');

/// Whole number with thousands separators: `count(1800)` → `1,800`.
String count(int value) => value.toString().replaceAllMapped(_thousands, (_) => ',');

/// Ringgit with thousands separators: `rm(1240)` → `RM 1,240.00`.
String rm(num value, {bool decimals = true}) {
  final parts = value.toStringAsFixed(decimals ? 2 : 0).split('.');
  final whole = parts[0].replaceAllMapped(_thousands, (_) => ',');
  return 'RM $whole${parts.length > 1 ? '.${parts[1]}' : ''}';
}

String hhmm(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'am' : 'pm'}';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String dmy(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';
