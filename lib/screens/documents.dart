import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';

/// Screen 3: Documents for one order (quotation, e-invoice, e-receipt).
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key, required this.orderId, this.initialTab = 1});

  final String orderId;

  /// 0 quotation, 1 e-invoice, 2 e-receipt.
  final int initialTab;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final order = context.select<ShopCubit, ShopOrder>((c) => c.state.orders.firstWhere((o) => o.id == widget.orderId));
    final number = order.id.split('-').last;
    final year = order.created.year;

    final (String title, String docNo, StatusChip chip) = switch (_tab) {
      0 => ('Quotation', 'QT-$year-$number', const StatusChip(label: 'Valid 14 days', tone: Tone.info)),
      1 => (
        'E-Invoice',
        'INV-$year-$number',
        const StatusChip(label: 'Sandbox valid', tone: Tone.success, icon: Icons.check_circle),
      ),
      _ => (
        'E-Receipt',
        'RCPT-$year-$number',
        order.paid
            ? const StatusChip(label: 'Paid', tone: Tone.success, icon: Icons.check_circle)
            : const StatusChip(label: 'Awaiting payment', tone: Tone.warning),
      ),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Documents', 'Dokumen')),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share),
            onPressed: () => showSnack(context, 'Share sheet opens with the PDF (demo).'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 0, label: Text(context.tr('Quotation', 'Sebut harga'))),
                  const ButtonSegment(value: 1, label: Text('E-invoice')),
                  const ButtonSegment(value: 2, label: Text('E-receipt')),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
              const SizedBox(height: 16),
              Card(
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
                                Text(title, style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                                Text('$docNo · ${dmy(order.created)}', style: t.textTheme.bodySmall),
                              ],
                            ),
                          ),
                          chip,
                        ],
                      ),
                      const SizedBox(height: 12),
                      const KeyValueRow('Seller', 'Kedai Cetak Maju Sdn Bhd', bold: true),
                      KeyValueRow('Buyer', '${order.customer} (individual)', bold: true),
                      const Divider(height: 24),
                      KeyValueRow(order.title, rm(order.subtotal)),
                      KeyValueRow('Delivery', rm(order.delivery)),
                      KeyValueRow('Tax', rm(order.tax)),
                      const Divider(height: 24),
                      KeyValueRow('Total', rm(order.total), bold: true),
                      if (_tab == 2 && order.paid) ...[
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
                            FakeQr(data: '$docNo|${order.total}'),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_tab == 2 ? 'Verification QR' : 'Validation QR', style: t.textTheme.titleSmall),
                                  Text(
                                    _tab == 2
                                        ? 'Staff can scan this QR to check the receipt is genuine.'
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => showSnack(context, '$docNo.pdf saved to Downloads (demo).'),
                      icon: const Icon(Icons.download),
                      label: const Text('Download PDF'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showSnack(context, 'Share sheet opens with the PDF (demo).'),
                      icon: const Icon(Icons.share),
                      label: const Text('Share'),
                    ),
                  ),
                ],
              ),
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
