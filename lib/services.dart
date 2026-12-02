/// Services that will run on the server.
///
/// In the final build these calls go to Firebase Cloud Functions, which hold
/// the PayPal and AI API keys so no key ships inside the APK. Until then the
/// Local* classes below run the same logic on the phone.
library;

import 'dart:math';

import 'models.dart';
import 'receipt_reader.dart';

export 'receipt_reader.dart' show ReceiptFields;

// Payments

class PaymentResult {
  const PaymentResult({required this.success, required this.reference});

  final bool success;
  final String reference;
}

abstract class PaymentService {
  Future<PaymentResult> pay({required double amount, required String description});
}

/// Simulates the PayPal sandbox create-and-capture flow. No money moves.
class LocalPaymentService implements PaymentService {
  @override
  Future<PaymentResult> pay({required double amount, required String description}) async {
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    final id = Random().nextInt(0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');
    return PaymentResult(success: true, reference: 'PAYID-SBX-$id');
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

/// Swap these for the Cloud Function clients when the backend is ready.
final PaymentService paymentService = LocalPaymentService();
final AiService aiService = LocalAiService();
