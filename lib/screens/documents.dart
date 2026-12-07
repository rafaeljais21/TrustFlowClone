import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n.dart';
import '../models.dart';
import '../myinvois.dart';
import '../pdf_documents.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';

/// Screen 3: quotation, e-invoice and e-receipt for one order.
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key, required this.orderId, this.initialType = DocType.invoice});

  final String orderId;
  final DocType initialType;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  late DocType _type = widget.initialType;
  bool _busy = false;

  Future<void> _export(ShopOrder order, {required bool share}) async {
    setState(() => _busy = true);
    try {
      final bytes = await buildDocumentPdf(_type, order);
      final name = '${documentNumber(_type, order)}.pdf';
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: name);
      } else {
        await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
      }
    } catch (_) {
      if (mounted) showSnack(context, 'Could not create the PDF. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportData(ShopOrder order) async {
    setState(() => _busy = true);
    try {
      final name = '${documentNumber(DocType.invoice, order)}-myinvois.json';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(utf8.encode(myInvoisJson(order)), mimeType: 'application/json')],
          fileNameOverrides: [name],
        ),
      );
    } catch (_) {
      if (mounted) showSnack(context, 'Could not export the data. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final order = context.select<ShopCubit, ShopOrder?>(
      (c) => c.state.orders.where((o) => o.id == widget.orderId).firstOrNull,
    );
    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('Documents', 'Dokumen'))),
        body: const LoadingView(),
      );
    }
    final number = documentNumber(_type, order);

    final chip = switch (_type) {
      DocType.quotation => const StatusChip(label: 'Valid 14 days', tone: Tone.info),
      // Nothing sends it to LHDN, so it must not look validated.
      DocType.invoice => const StatusChip(label: 'Not sent to LHDN', tone: Tone.info),
      DocType.receipt =>
        order.paid
            ? const StatusChip(label: 'Paid', tone: Tone.success, icon: Icons.check_circle)
            : const StatusChip(label: 'Awaiting payment', tone: Tone.warning),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Documents', 'Dokumen')),
        actions: [
          IconButton(
            tooltip: 'Share PDF',
            icon: const Icon(Icons.share),
            onPressed: _busy ? null : () => _export(order, share: true),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              PillTabs<DocType>(
                tabs: [
                  PillTab(DocType.quotation, context.tr('Quotation', 'Sebut harga')),
                  const PillTab(DocType.invoice, 'E-invoice'),
                  const PillTab(DocType.receipt, 'E-receipt'),
                ],
                selected: _type,
                onChanged: (v) => setState(() => _type = v),
              ),
              const SizedBox(height: 16),
              AnimatedSwitcher(
                duration: motionDuration(context, 200),
                child: Card(
                  key: ValueKey(_type),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _type.title,
                                    style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  Text('$number · ${dmy(order.created)}', style: t.textTheme.bodySmall),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: chip),
                          ],
                        ),
                        const SizedBox(height: 12),
                        KeyValueRow('Seller', kShop.name, bold: true),
                        KeyValueRow('Buyer', '${order.customer} (individual)', bold: true),
                        const Divider(height: 24),
                        KeyValueRow(order.title, rm(order.subtotal)),
                        KeyValueRow('Delivery', rm(order.delivery)),
                        KeyValueRow('Tax', rm(order.tax)),
                        const Divider(height: 24),
                        KeyValueRow('Total', rm(order.total), bold: true),
                        if (_type == DocType.receipt && order.paid) ...[
                          const SizedBox(height: 4),
                          KeyValueRow('Payment', order.paymentRef ?? 'Paid at counter'),
                        ],
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: t.colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              DocumentQr(data: verificationPayload(_type, order), size: 64),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _type == DocType.receipt ? 'Verification QR' : 'Validation QR',
                                      style: t.textTheme.titleSmall,
                                    ),
                                    Text(
                                      _type == DocType.receipt
                                          ? 'Staff scan this QR and TrustFlow checks it against the live order, so a changed copy is caught.'
                                          : 'MyInvois-compatible data. TrustFlow does not claim LHDN certification.',
                                      style: t.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : () => _export(order, share: false),
                      icon: const Icon(Icons.download),
                      label: const Text('Download PDF'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _export(order, share: true),
                      icon: const Icon(Icons.share),
                      label: const Text('Share'),
                    ),
                  ),
                ],
              ),
              if (_type == DocType.invoice) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _exportData(order),
                  icon: const Icon(Icons.data_object),
                  label: const Text('Export MyInvois data (JSON)'),
                ),
                const SizedBox(height: 4),
                Text(
                  'General-public (consolidated) format, so your name is not in the file. '
                  'Not submitted to LHDN. The shop tax numbers are samples.',
                  style: t.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: StatusChip(
                  label: 'Consolidated B2C e-invoice available for walk-in sales',
                  tone: Tone.info,
                  icon: Icons.description,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
