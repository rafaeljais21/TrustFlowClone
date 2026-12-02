import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../services.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';
import 'qr_scanner.dart';

/// Screen 9: AI receipt and QR check at the counter.
class AiCheckScreen extends StatefulWidget {
  const AiCheckScreen({super.key, this.initialOrderId, this.qrMode = false});

  /// Set when opened from an order, so the check is for that order.
  final String? initialOrderId;

  /// Opens on the shop QR check instead of the receipt check.
  final bool qrMode;

  @override
  State<AiCheckScreen> createState() => _AiCheckScreenState();
}

class _AiCheckScreenState extends State<AiCheckScreen> {
  late int _mode = widget.qrMode ? 1 : 0; // 0 receipt, 1 shop QR
  late String? _orderId = widget.initialOrderId;
  bool _busy = false;
  ReceiptCheckResult? _receipt;
  SampleReceipt? _sample;
  QrCheckResult? _qr;

  /// The order the payment is for: the owner's pick, or a sensible default.
  String? _selectedOrder(List<ShopOrder> open) {
    if (open.any((o) => o.id == _orderId)) return _orderId;
    // Default to the first order still waiting for payment.
    final unpaid = open.where((o) => !o.paid).firstOrNull;
    return unpaid?.id ?? (open.isEmpty ? null : open.first.id);
  }

  Future<void> _pickReceipt(String orderId, String source) async {
    final sample = await showModalBottomSheet<SampleReceipt>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  source == 'camera' ? 'Choose a receipt to scan' : 'Choose a receipt from the gallery',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Labelled test receipts from the evaluation set'),
              ),
              for (final s in sampleReceipts)
                ListTile(
                  leading: const Icon(Icons.receipt),
                  title: Text(s.label),
                  subtitle: Text(s.description),
                  onTap: () => Navigator.pop(c, s),
                ),
            ],
          ),
        ),
      ),
    );
    if (sample == null || !mounted) return;

    final shop = context.read<ShopCubit>();
    final order = shop.state.orders.firstWhere((o) => o.id == orderId);
    setState(() {
      _orderId = orderId;
      _busy = true;
      _receipt = null;
      _sample = sample;
    });
    final result = await aiService.checkReceipt(
      sample,
      expectedAmount: order.total,
      seenReferences: shop.state.receiptRefs,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _receipt = result;
    });
    // Remember the reference so a reused receipt is caught next time.
    await runAction(context, () => shop.recordReceiptRef(sample.reference, orderId: order.id));
    if (result.level == RiskLevel.high && mounted) {
      await runAction(
        context,
        () => shop.addIncident(
          title: 'High-risk receipt',
          detail: '${sample.label}: ${result.reasons.where((r) => !r.ok).map((r) => r.text).join('; ')}',
          orderId: order.id,
          kind: IncidentKind.receipt,
        ),
        done: 'High risk. Saved to incidents.',
      );
    }
  }

  Future<void> _scanCounterQr() async {
    final payload = await scanQr(
      context,
      title: 'Scan counter QR',
      hint: 'Point at the payment QR customers scan at your counter',
      testCodes: [for (final q in qrSamples) TestCode(q.label, q.payload)],
    );
    if (payload != null && mounted) await _checkQr(payload);
  }

  Future<void> _checkQr(String payload) async {
    setState(() {
      _busy = true;
      _qr = null;
    });
    final result = await aiService.checkQr(payload, kShop);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _qr = result;
    });
    if (!result.ok) {
      await runAction(
        context,
        () => context.read<ShopCubit>().addIncident(
          title: 'QR mismatch',
          detail: 'Counter QR pays ${result.scannedPayee} (${result.scannedName}).',
          kind: IncidentKind.qr,
        ),
        done: 'QR does not match your shop. Saved to incidents.',
      );
    }
  }

  Future<void> _flag() async {
    final r = _receipt;
    if (r == null) return;
    await runAction(
      context,
      () => context.read<ShopCubit>().addIncident(
        title: 'Receipt flagged by staff',
        detail: '${_sample?.label ?? 'Receipt'} · ${r.level.label} · ref ${r.reference}',
        orderId: _orderId,
        kind: IncidentKind.receipt,
      ),
      done: 'Flagged and saved to incidents.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final orders = context.select<ShopCubit, List<ShopOrder>>((c) => c.state.orders);
    final open = orders.where((o) => o.stage != OrderStage.done).toList();
    final orderId = _selectedOrder(open);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Check payment', 'Semak bayaran'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              PillTabs<int>(
                tabs: const [
                  PillTab(0, 'Receipt', icon: Icons.receipt_long),
                  PillTab(1, 'Shop QR', icon: Icons.qr_code_2),
                ],
                selected: _mode,
                onChanged: (v) => setState(() => _mode = v),
              ),
              const SizedBox(height: 16),
              if (_mode == 0) ...[
                if (orderId == null)
                  const EmptyState(icon: Icons.receipt_long, title: 'No open orders to check')
                else ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey(orderId),
                    initialValue: orderId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Payment is for order'),
                    items: [
                      for (final o in open)
                        DropdownMenuItem(
                          value: o.id,
                          child: Text('#${o.id} · ${rm(o.total)}', overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _orderId = v;
                      _receipt = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: t.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const _ReceiptThumb(),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: _busy ? null : () => _pickReceipt(orderId, 'camera'),
                                icon: const Icon(Icons.photo_camera),
                                label: const Text('Camera'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : () => _pickReceipt(orderId, 'gallery'),
                                icon: const Icon(Icons.image),
                                label: const Text('Gallery'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: _busy
                        ? const _Analysing()
                        : _receipt != null
                        ? _RiskCard(key: ValueKey(_receipt), result: _receipt!)
                        : const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'AI gives a risk level, never proof. Confirm in your bank app before releasing the order.',
                    style: t.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _receipt == null
                              ? null
                              : () async {
                                  final ok = await runAction(
                                    context,
                                    () => context.read<ShopCubit>().markPaid(orderId),
                                    done: '#$orderId payment confirmed. The next step is the pickup QR.',
                                  );
                                  // Opened from an order: go back to its trail.
                                  if (ok && widget.initialOrderId != null && context.mounted) {
                                    Navigator.of(context).pop();
                                  }
                                },
                          icon: const Icon(Icons.check_circle),
                          label: const Text('Confirm in bank app'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: toneColors(context, Tone.danger).bg,
                          foregroundColor: toneColors(context, Tone.danger).fg,
                        ),
                        onPressed: _receipt == null ? null : _flag,
                        icon: const Icon(Icons.flag),
                        label: const Text('Flag'),
                      ),
                    ],
                  ),
                ],
              ] else ...[
                Text(
                  'QR Guard compares the payment QR at your counter with your registered account.',
                  style: t.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.verified_user),
                    title: Text(kShop.name),
                    subtitle: Text('Registered payee ${kShop.payeeId}'),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _scanCounterQr,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan the counter QR'),
                ),
                const SizedBox(height: 8),
                if (_busy)
                  const _Analysing()
                else if (_qr != null)
                  NoticeBar(
                    text: _qr!.ok
                        ? 'QR matches your registered account.'
                        : 'QR pays ${_qr!.scannedName} (${_qr!.scannedPayee}). Replace the sticker now.',
                    tone: _qr!.ok ? Tone.success : Tone.danger,
                    icon: _qr!.ok ? Icons.check_circle : Icons.gpp_bad,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReceiptThumb extends StatelessWidget {
  const _ReceiptThumb();

  @override
  Widget build(BuildContext context) {
    Widget line(double w, Color c) =>
        Container(width: w, height: 6, margin: const EdgeInsets.only(bottom: 6), color: c);
    return ExcludeSemantics(
      child: Container(
        width: 90,
        height: 120,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(40, Colors.black26),
            line(70, Colors.black12),
            line(60, Colors.black12),
            const SizedBox(height: 10),
            line(70, const Color(0xFFFCE3B0)),
            line(50, Colors.black12),
          ],
        ),
      ),
    );
  }
}

class _Analysing extends StatelessWidget {
  const _Analysing();

  @override
  Widget build(BuildContext context) => const Card(
    child: Padding(
      padding: EdgeInsets.all(20),
      child: Row(
        children: [
          SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
          SizedBox(width: 16),
          Expanded(child: Text('Reading the receipt and checking the rules…')),
        ],
      ),
    ),
  );
}

class _RiskCard extends StatelessWidget {
  const _RiskCard({super.key, required this.result});

  final ReceiptCheckResult result;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final tone = switch (result.level) {
      RiskLevel.low => Tone.success,
      RiskLevel.check => Tone.warning,
      RiskLevel.high => Tone.danger,
    };
    final c = toneColors(context, tone);
    return Semantics(
      liveRegion: true,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.fg, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('AI risk level', style: t.textTheme.bodySmall),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      result.level.label,
                      style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: c.fg),
                    ),
                  ),
                  const StatusChip(label: 'Not proof', tone: Tone.warning),
                ],
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: result.score,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
                color: c.fg,
                backgroundColor: c.bg,
                semanticsLabel: 'Risk score',
                semanticsValue: '${(result.score * 100).round()}',
              ),
              const SizedBox(height: 12),
              for (final r in result.reasons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        r.ok ? Icons.check_circle : Icons.warning_amber,
                        size: 20,
                        color: r.ok ? const Color(0xFF1E7B34) : toneColors(context, Tone.warning).fg,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(r.text, style: t.textTheme.bodyLarge)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
