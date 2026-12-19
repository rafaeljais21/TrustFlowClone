/// Services that will run on the server.
///
/// In the final build these calls go to Firebase Cloud Functions, which hold
/// the PayPal and AI API keys so no key ships inside the APK. Until then the
/// Local* classes below run the same logic on the phone.
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repository.dart';
import 'data/supabase_repository.dart';
import 'models.dart';
import 'receipt_reader.dart';
import 'screens/paypal_webview.dart';

export 'receipt_reader.dart' show ReceiptFields;

// Payments

class PaymentResult {
  const PaymentResult({required this.success, required this.reference, this.order, this.cancelled = false});

  final bool success;
  final String reference;

  /// Populated when the server-side PayPal capture created or updated the order.
  final ShopOrder? order;
  final bool cancelled;
}

abstract class PaymentService {
  Future<PaymentResult> pay({required double amount, required String description});

  Future<PaymentResult> payForCart({
    required BuildContext context,
    required List<CartItem> items,
    required double deliveryFee,
  });

  Future<PaymentResult> payForExistingOrder({required BuildContext context, required ShopOrder order});

  Future<PaymentResult> payForProPlan({required BuildContext context});
}

/// Simulates the PayPal sandbox create-and-capture flow for offline tests.
class LocalPaymentService implements PaymentService {
  @override
  Future<PaymentResult> pay({required double amount, required String description}) async {
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    final id = Random().nextInt(0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');
    return PaymentResult(success: true, reference: 'PAYID-SBX-$id');
  }

  @override
  Future<PaymentResult> payForCart({
    required BuildContext context,
    required List<CartItem> items,
    required double deliveryFee,
  }) {
    final total = items.fold<double>(0, (s, i) => s + i.total) + deliveryFee;
    return pay(amount: total, description: 'TrustFlow order');
  }

  @override
  Future<PaymentResult> payForExistingOrder({required BuildContext context, required ShopOrder order}) =>
      pay(amount: order.total, description: 'TrustFlow #${order.id}');

  @override
  Future<PaymentResult> payForProPlan({required BuildContext context}) =>
      pay(amount: 19, description: 'Shop Pro monthly');
}

/// Real PayPal Sandbox checkout backed by Supabase Edge Functions
/// (`paypal-create-order` and `paypal-capture-order`) and [PayPalWebViewScreen].
class SupabasePayPalService implements PaymentService {
  SupabasePayPalService(this._client);

  final SupabaseClient _client;

  @override
  Future<PaymentResult> pay({required double amount, required String description}) {
    throw const AppException('Use PayPal checkout from cart, order detail, or Shop Pro.');
  }

  @override
  Future<PaymentResult> payForCart({
    required BuildContext context,
    required List<CartItem> items,
    required double deliveryFee,
  }) => _runFlow(
    context,
    createBody: {
      'purpose': 'order',
      'items': [
        for (final i in items) {'product_id': i.productId, 'qty': i.qty, 'lamination': i.lamination},
      ],
      'delivery_fee': deliveryFee,
    },
    title: 'Pay with PayPal',
  );

  @override
  Future<PaymentResult> payForExistingOrder({required BuildContext context, required ShopOrder order}) => _runFlow(
    context,
    createBody: {'purpose': 'existing_order', 'order_id': order.id},
    title: 'Pay #${order.id}',
  );

  @override
  Future<PaymentResult> payForProPlan({required BuildContext context}) => _runFlow(
    context,
    createBody: {'purpose': 'pro_plan'},
    title: 'Shop Pro · PayPal',
  );

  Future<PaymentResult> _runFlow(
    BuildContext context, {
    required Map<String, dynamic> createBody,
    required String title,
  }) async {
    final navigator = Navigator.of(context);
    final created = await _invoke('paypal-create-order', createBody);
    final approveUrl = created['approve_url'] as String?;
    final returnUrl = created['return_url'] as String? ?? 'https://trustflow.local/paypal-return';
    final cancelUrl = created['cancel_url'] as String? ?? 'https://trustflow.local/paypal-cancel';
    final paypalOrderId = created['paypal_order_id'] as String?;

    if (approveUrl == null || paypalOrderId == null) {
      throw const AppException('PayPal did not return a checkout link.');
    }

    final approval = await navigator.push<PayPalApprovalResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PayPalWebViewScreen(
          approveUrl: approveUrl,
          returnUrl: returnUrl,
          cancelUrl: cancelUrl,
          paypalOrderId: paypalOrderId,
          title: title,
          onConfirmCapture: (id) async {
            final res = await _invoke('paypal-capture-order', {'paypal_order_id': id});
            if (res['pending_approval'] == true) return null;
            return res;
          },
        ),
      ),
    );

    if (approval == null || !approval.approved) {
      return const PaymentResult(success: false, reference: '', cancelled: true);
    }

    final resolvedId = approval.paypalOrderId.isNotEmpty ? approval.paypalOrderId : paypalOrderId;
    final captured = approval.capturedData ?? await _invoke('paypal-capture-order', {'paypal_order_id': resolvedId});
    if (captured['pending_approval'] == true) {
      throw AppException((captured['message'] ?? 'PayPal approval was not completed.').toString());
    }

    final orderMap = captured['order'];
    final order = orderMap is Map ? orderFromServerMap(Map<String, dynamic>.from(orderMap)) : null;
    final ref = captured['reference'] as String? ?? resolvedId;
    return PaymentResult(success: true, reference: ref, order: order);
  }

  Future<Map<String, dynamic>> _invoke(String fn, Map<String, dynamic> body) async {
    try {
      final res = await _client.functions.invoke(fn, body: body);
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : <String, dynamic>{};
      if (res.status < 200 || res.status >= 300 || data['error'] != null) {
        throw AppException((data['error'] ?? 'PayPal server error (${res.status}).').toString());
      }
      return data;
    } on FunctionException catch (e) {
      final details = e.details;
      final msg = details is Map && details['error'] != null
          ? details['error'].toString()
          : (e.reasonPhrase ?? 'Could not reach PayPal payment server.');
      throw AppException(msg);
    }
  }
}

// AI checks

enum RiskLevel { low, check, high }

extension RiskLevelLabel on RiskLevel {
  String get label => switch (this) {
    RiskLevel.low => 'Low risk',
    RiskLevel.check => 'Check carefully',
    RiskLevel.high => 'High risk',
  };
}

class RiskReason {
  const RiskReason(this.text, {this.ok = false});

  final String text;
  final bool ok;
}

class ReceiptCheckResult {
  const ReceiptCheckResult({required this.level, required this.reasons, required this.score, required this.reference});

  final RiskLevel level;
  final List<RiskReason> reasons;

  /// 0 = no warning signs, 1 = very likely fake.
  final double score;
  final String reference;
}

/// A payment screenshot, as the OCR step would read it.
class SampleReceipt {
  const SampleReceipt({
    required this.label,
    required this.description,
    required this.reference,
    required this.minutesFromOrder,
    required this.statusText,
    this.amountDelta = 0,
    this.fontMismatch = false,
  });

  final String label;
  final String description;
  final String reference;
  final int minutesFromOrder;
  final String statusText;
  final double amountDelta;
  final bool fontMismatch;

  /// The fields the OCR step would read from this receipt for an order of
  /// [expectedAmount], with "now" as the time of the check.
  ReceiptFields toFields(double expectedAmount, {DateTime? now}) => ReceiptFields(
    amount: expectedAmount + amountDelta,
    reference: reference,
    status: statusText,
    paidAt: (now ?? DateTime.now()).subtract(Duration(minutes: minutesFromOrder)),
    fontMismatch: fontMismatch,
  );
}

/// Labelled test receipts. The team's own redacted receipts are added to this
/// set for the precision and recall measurement.
const sampleReceipts = [
  SampleReceipt(
    label: 'Clean transfer',
    description: 'DuitNow transfer, correct amount, sent 4 min ago',
    reference: 'DN2611271045',
    minutesFromOrder: 4,
    statusText: 'Successful',
  ),
  SampleReceipt(
    label: 'Reused reference',
    description: 'Same reference as an older receipt, sent hours earlier',
    reference: 'DN2611220931',
    minutesFromOrder: 95,
    statusText: 'Successful',
  ),
  SampleReceipt(
    label: 'Scheduled transfer',
    description: 'Looks paid, but the transfer is only scheduled',
    reference: 'DN2611271102',
    minutesFromOrder: 2,
    statusText: 'Scheduled',
  ),
  SampleReceipt(
    label: 'Edited amount',
    description: 'Amount digits were edited in a photo app',
    reference: 'DN2611271110',
    minutesFromOrder: 3,
    statusText: 'Successful',
    fontMismatch: true,
  ),
];

class QrSample {
  const QrSample(this.label, this.payload);

  final String label;
  final String payload;
}

const qrSamples = [
  QrSample('Shop counter QR', 'DUITNOW|DN-6012-8843|Kedai Cetak Maju Sdn Bhd'),
  QrSample('Sticker found on the table', 'DUITNOW|DN-7731-0042|AL TRADING ENTERPRISE'),
];

/// Reads the payee and merchant name from a payment QR. Handles real
/// DuitNow / EMVCo QR codes (as printed on counter stickers), the test format
/// `DUITNOW|payee|name`, and a bare shop code.
({String payee, String name}) parseMerchantQr(String payload) {
  final text = payload.trim();
  if (text.startsWith('000201')) {
    final fields = parseTlv(text);
    var payee = '';
    // Tags 26 to 51 hold the merchant account; inside, 00 is the scheme id.
    for (var tag = 26; tag <= 51 && payee.isEmpty; tag++) {
      final account = fields[tag.toString()];
      if (account == null) continue;
      final inner = parseTlv(account);
      payee = inner['02'] ?? inner['01'] ?? inner.entries.where((e) => e.key != '00').firstOrNull?.value ?? '';
    }
    return (payee: payee, name: fields['59'] ?? '');
  }
  final parts = text.split('|');
  return (payee: parts.length > 1 ? parts[1].trim() : text, name: parts.length > 2 ? parts[2].trim() : '');
}

/// EMVCo tag-length-value fields: two-digit tag, two-digit length, value.
/// Stops at the first malformed field instead of throwing.
Map<String, String> parseTlv(String data) {
  final out = <String, String>{};
  var i = 0;
  while (i + 4 <= data.length) {
    final tag = data.substring(i, i + 2);
    final len = int.tryParse(data.substring(i + 2, i + 4));
    if (len == null || i + 4 + len > data.length) break;
    out[tag] = data.substring(i + 4, i + 4 + len);
    i += 4 + len;
  }
  return out;
}

class QrCheckResult {
  const QrCheckResult({
    required this.scannedName,
    required this.scannedPayee,
    required this.nameMatches,
    required this.payeeMatches,
  });

  final String scannedName;
  final String scannedPayee;
  final bool nameMatches;
  final bool payeeMatches;

  bool get ok => nameMatches && payeeMatches;
}

/// Fields the AI order intake pulls out of a messy chat message.
class QuoteDraft {
  const QuoteDraft({this.productId, this.qty, this.paper, this.deadline});

  final String? productId;
  final int? qty;
  final String? paper;
  final String? deadline;

  int get filled => [productId, qty, paper, deadline].where((f) => f != null).length;
}

abstract class AiService {
  Future<ReceiptCheckResult> checkReceipt(
    ReceiptFields receipt, {
    required double expectedAmount,
    required Set<String> seenReferences,
  });

  Future<QrCheckResult> checkQr(String payload, Merchant registered);

  Future<QuoteDraft> parseOrder(String text);
}

/// Rules engine that runs on the phone. The server version sends the OCR text
/// to a Cloud Function, which adds a language-model explanation on top.
/// The rules engine. A field the OCR could not read is a reason to look
/// closer, never a reason to pass.
ReceiptCheckResult scoreReceipt(
  ReceiptFields receipt, {
  required double expectedAmount,
  required Set<String> seenReferences,
  DateTime? now,
}) {
  final reasons = <RiskReason>[];
  var warnings = 0;
  var severe = false;

  final amount = receipt.amount;
  if (amount == null) {
    warnings++;
    reasons.add(RiskReason('Could not read the amount. Compare it with ${rm(expectedAmount)} by eye'));
  } else if ((amount - expectedAmount).abs() < 0.01) {
    reasons.add(RiskReason('Amount matches order: ${rm(expectedAmount)}', ok: true));
  } else {
    severe = true;
    reasons.add(RiskReason('Amount ${rm(amount)} does not match order ${rm(expectedAmount)}'));
  }

  final ref = receipt.reference;
  if (ref == null) {
    warnings++;
    reasons.add(const RiskReason('No reference number found on the receipt'));
  } else if (seenReferences.contains(ref)) {
    warnings++;
    reasons.add(RiskReason('Reference $ref appeared on an earlier receipt'));
  } else {
    reasons.add(RiskReason('Reference $ref not seen before', ok: true));
  }

  final paidAt = receipt.paidAt;
  if (paidAt == null) {
    warnings++;
    reasons.add(const RiskReason('No payment date or time found'));
  } else {
    final minutes = (now ?? DateTime.now()).difference(paidAt).inMinutes;
    if (minutes < -5) {
      severe = true;
      reasons.add(const RiskReason('Payment time is in the future'));
    } else if (minutes > 30) {
      warnings++;
      reasons.add(RiskReason('Paid ${_ago(minutes)}, outside the expected payment window'));
    } else {
      reasons.add(RiskReason('Paid ${_ago(minutes)}', ok: true));
    }
  }

  final status = receipt.status;
  if (status == null) {
    warnings++;
    reasons.add(const RiskReason('No "Successful" status found'));
  } else if (const ['successful', 'success', 'completed', 'approved', 'berjaya'].contains(status.toLowerCase())) {
    reasons.add(RiskReason('Status says "$status"', ok: true));
  } else {
    severe = true;
    reasons.add(RiskReason('Status says "$status", not "Successful"'));
  }

  if (receipt.fontMismatch) {
    severe = true;
    reasons.add(const RiskReason('Amount text looks different from the rest of the receipt'));
  }

  final level = severe
      ? RiskLevel.high
      : warnings > 0
      ? RiskLevel.check
      : RiskLevel.low;
  final score = severe ? 0.9 : (warnings == 0 ? 0.15 : min(0.8, 0.3 + 0.15 * warnings));
  return ReceiptCheckResult(level: level, reasons: reasons, score: score, reference: ref ?? '');
}

String _ago(int minutes) => minutes < 1
    ? 'just now'
    : minutes < 60
    ? '$minutes min ago'
    : minutes < 60 * 24
    ? '${minutes ~/ 60} h ago'
    : '${minutes ~/ (60 * 24)} days ago';

class LocalAiService implements AiService {
  @override
  Future<ReceiptCheckResult> checkReceipt(
    ReceiptFields receipt, {
    required double expectedAmount,
    required Set<String> seenReferences,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return scoreReceipt(receipt, expectedAmount: expectedAmount, seenReferences: seenReferences);
  }

  @override
  Future<QrCheckResult> checkQr(String payload, Merchant registered) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final (:payee, :name) = parseMerchantQr(payload);
    final byCode = payee.toUpperCase() == registered.code;
    return QrCheckResult(
      scannedName: byCode ? registered.name : (name.isEmpty ? 'Unknown merchant' : name),
      scannedPayee: byCode ? registered.payeeId : payee,
      nameMatches: byCode || name.toLowerCase() == registered.name.toLowerCase(),
      payeeMatches: byCode || payee == registered.payeeId,
    );
  }

  static const _productKeywords = {
    'p-wedding': ['kahwin', 'wedding', 'jemputan', 'invite'],
    'p-flyer': ['flyer', 'risalah', 'brochure'],
    'p-banner': ['banner', 'bunting', 'roll-up', 'rollup'],
    'p-bizcard': ['business card', 'kad nama', 'name card'],
  };

  static const _days = {
    'isnin': 'Monday',
    'monday': 'Monday',
    'selasa': 'Tuesday',
    'tuesday': 'Tuesday',
    'rabu': 'Wednesday',
    'wednesday': 'Wednesday',
    'khamis': 'Thursday',
    'thursday': 'Thursday',
    'jumaat': 'Friday',
    'friday': 'Friday',
    'sabtu': 'Saturday',
    'saturday': 'Saturday',
    'ahad': 'Sunday',
    'sunday': 'Sunday',
    'esok': 'Tomorrow',
    'tomorrow': 'Tomorrow',
  };

  @override
  Future<QuoteDraft> parseOrder(String text) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    final lower = text.toLowerCase();

    String? productId;
    for (final entry in _productKeywords.entries) {
      if (entry.value.any(lower.contains)) {
        productId = entry.key;
        break;
      }
    }

    // A quantity is a bare number: not part of "A6" and not a paper weight.
    final qtyMatch = RegExp(r'(?<![a-z\d])(\d{1,6})(?!\d)(?!\s*gsm)').firstMatch(lower);
    final paperMatch = RegExp(r'(\d{2,3})\s*gsm').firstMatch(lower);

    String? deadline;
    for (final entry in _days.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(lower)) {
        deadline = entry.value;
        break;
      }
    }

    return QuoteDraft(
      productId: productId,
      qty: qtyMatch == null ? null : int.parse(qtyMatch.group(1)!),
      paper: paperMatch == null ? null : '${paperMatch.group(1)}gsm art card',
      deadline: deadline,
    );
  }
}

/// Live builds swap [paymentService] to [SupabasePayPalService] in main.dart.
/// Tests keep [LocalPaymentService] so the test suite runs offline.
PaymentService paymentService = LocalPaymentService();
final AiService aiService = LocalAiService();
