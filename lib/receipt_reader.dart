/// Reads a payment receipt screenshot on the phone: OCR with Google ML Kit,
/// then plain rules pull out the amount, reference, status and time.
/// The image is never uploaded and is deleted as soon as it has been read.
library;

import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// What the check knows about a receipt. A null field could not be read.
class ReceiptFields {
  const ReceiptFields({
    this.amount,
    this.reference,
    this.status,
    this.paidAt,
    this.fontMismatch = false,
    this.rawText = '',
  });

  final double? amount;
  final String? reference;

  /// Status wording as printed, e.g. "Successful" or "Scheduled".
  final String? status;
  final DateTime? paidAt;

  /// Only set for labelled test receipts; OCR cannot see edited digits.
  final bool fontMismatch;
  final String rawText;
}

final _amount = RegExp(
  r'(?:RM|MYR)\s*([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{2})?|[0-9]+(?:\.[0-9]{2})?)',
  caseSensitive: false,
);
final _reference = RegExp(
  r'(?:reference|ref\.?|transaction|txn|trx)\s*(?:no\.?|number|id|code)?\s*[:#.]?\s*\n?\s*([A-Z0-9][A-Z0-9\-]{5,})',
  caseSensitive: false,
);
final _dateTime = RegExp(
  r'(\d{1,2})[\s/\-.]([A-Za-z]{3,9}|\d{1,2})[\s/\-.,]+(\d{4})[\s,]+(?:at\s+)?(\d{1,2}):(\d{2})(?::\d{2})?\s*([AaPp][Mm])?',
);
const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/// Words that mean the money has not (yet) moved, checked before "successful"
/// because "unsuccessful" contains it.
const _notPaidWords = ['unsuccessful', 'failed', 'scheduled', 'pending', 'processing', 'rejected', 'cancelled'];
const _paidWords = ['successful', 'success', 'completed', 'approved', 'berjaya'];

/// Pulls the receipt fields out of OCR text. Pure, so it is unit-tested.
ReceiptFields parseReceiptText(String text) {
  final lower = text.toLowerCase();

  // The largest ringgit figure is the transfer amount; fees and balances are smaller
  // on a transfer receipt, and the amount is usually printed large.
  double? amount;
  for (final m in _amount.allMatches(text)) {
    final v = double.tryParse(m.group(1)!.replaceAll(',', ''));
    if (v != null && (amount == null || v > amount)) amount = v;
  }

  final reference = _reference.firstMatch(text)?.group(1)?.toUpperCase();

  String? status;
  for (final w in [..._notPaidWords, ..._paidWords]) {
    if (RegExp('\\b$w\\b').hasMatch(lower)) {
      status = w[0].toUpperCase() + w.substring(1);
      break;
    }
  }

  DateTime? paidAt;
  final d = _dateTime.firstMatch(text);
  if (d != null) {
    final day = int.parse(d.group(1)!);
    final monthText = d.group(2)!.toLowerCase();
    final month = int.tryParse(monthText) ?? (_months.indexWhere((m) => monthText.startsWith(m)) + 1);
    final year = int.parse(d.group(3)!);
    var hour = int.parse(d.group(4)!);
    final minute = int.parse(d.group(5)!);
    final ampm = d.group(6)?.toLowerCase();
    if (ampm == 'pm' && hour < 12) hour += 12;
    if (ampm == 'am' && hour == 12) hour = 0;
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31 && hour < 24 && minute < 60) {
      paidAt = DateTime(year, month, day, hour, minute);
    }
  }

  return ReceiptFields(amount: amount, reference: reference, status: status, paidAt: paidAt, rawText: text);
}

/// OCRs the image at [path] on the phone, then deletes the image.
Future<ReceiptFields> readReceiptImage(String path) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    return parseReceiptText(result.text);
  } finally {
    await recognizer.close();
    // PDPA: keep receipt images only as long as needed to read them.
    try {
      await File(path).delete();
    } catch (_) {}
  }
}
