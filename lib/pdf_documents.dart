import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';

enum DocType { quotation, invoice, receipt }

extension DocTypeInfo on DocType {
  String get title => switch (this) {
    DocType.quotation => 'Quotation',
    DocType.invoice => 'E-Invoice',
    DocType.receipt => 'E-Receipt',
  };

  String get prefix => switch (this) {
    DocType.quotation => 'QT',
    DocType.invoice => 'INV',
    DocType.receipt => 'RCPT',
  };
}

String documentNumber(DocType type, ShopOrder order) =>
    '${type.prefix}-${order.created.year}-${order.id.split('-').last}';

/// Text inside the verification QR. Staff scan it to look the document up.
String verificationPayload(DocType type, ShopOrder order) =>
    'TRUSTFLOW|${documentNumber(type, order)}|${order.id}|${order.total.toStringAsFixed(2)}';

String _money(double v) => v.toStringAsFixed(2);

Future<Uint8List> buildDocumentPdf(DocType type, ShopOrder order) {
  const brand = PdfColor.fromInt(0xFF1F5AA6);
  final number = documentNumber(type, order);
  final doc = pw.Document(title: '${type.title} $number', author: kShop.name);

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(kShop.name, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                  pw.Text(kShop.area),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    type.title,
                    style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: brand),
                  ),
                  pw.Text(number),
                  pw.Text(dmy(order.created)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 28),
          pw.Text('Bill to', style: const pw.TextStyle(color: PdfColors.grey700)),
          pw.Text(order.customer, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.Text('Order #${order.id}'),
          pw.SizedBox(height: 20),
          pw.TableHelper.fromTextArray(
            headers: ['Description', 'Amount (RM)'],
            data: [
              [order.title, _money(order.subtotal)],
              ['Delivery', _money(order.delivery)],
              ['Tax', _money(order.tax)],
            ],
            headerDecoration: const pw.BoxDecoration(color: brand),
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
            cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
            border: null,
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          ),
          pw.Divider(),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Total  RM ${_money(order.total)}',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
          ),
          if (type == DocType.receipt)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 8),
              child: pw.Text(order.paid ? 'Paid. Reference: ${order.paymentRef ?? 'paid at counter'}' : 'Not paid yet'),
            ),
          if (type == DocType.quotation)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 8),
              child: pw.Text('This quotation is valid for 14 days.'),
            ),
          pw.Spacer(),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: verificationPayload(type, order),
                width: 80,
                height: 80,
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                child: pw.Text(
                  type == DocType.receipt
                      ? 'Scan this QR in TrustFlow to check that the receipt is genuine.'
                      : 'MyInvois-compatible data. TrustFlow does not claim LHDN certification.',
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return doc.save();
}
