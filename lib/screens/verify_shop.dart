import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../services.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';

/// Screen 7: Verify shop by QR (QR Guard, customer side).
class VerifyShopScreen extends StatefulWidget {
  const VerifyShopScreen({super.key});

  @override
  State<VerifyShopScreen> createState() => _VerifyShopScreenState();
}

class _VerifyShopScreenState extends State<VerifyShopScreen> {
  QrCheckResult? _result;
  bool _checking = false;

  Future<void> _check(String payload) async {
    setState(() {
      _checking = true;
      _result = null;
    });
    final result = await aiService.checkQr(payload, kShop);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _result = result;
    });
  }

  /// No camera plugin yet: pick one of the demo QR codes instead.
  Future<void> _scan() async {
    final payload = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Demo scan: choose a QR', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            for (final s in qrSamples)
              ListTile(
                leading: const Icon(Icons.qr_code_2),
                title: Text(s.label),
                subtitle: Text(s.payload, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(c, s.payload),
              ),
          ],
        ),
      ),
    );
    if (payload != null) await _check(payload);
  }

  Future<void> _enterCode() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Enter shop code'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Code printed under the QR', hintText: 'e.g. KCM-PR-001'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Check')),
        ],
      ),
    );
    ctrl.dispose();
    if (code != null && code.trim().isNotEmpty) await _check('CODE|${code.trim()}');
  }

  void _report() {
    final r = _result;
    context.read<ShopCubit>().addIncident(
      title: 'QR mismatch',
      detail: r == null
          ? 'Customer reported a suspicious QR at the counter.'
          : 'Customer scanned payee ${r.scannedPayee} (${r.scannedName}).',
      orderId: '—',
      kind: IncidentKind.qr,
    );
    showSnack(context, 'Reported to the shop owner. Do not pay with this QR.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Verify shop', 'Sahkan kedai'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Semantics(
                button: true,
                label: 'Scan the shop payment QR',
                child: GestureDetector(
                  onTap: _checking ? null : _scan,
                  child: AspectRatio(
                    aspectRatio: 1.1,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C1E24),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Stack(
                        children: [
                          const Positioned.fill(child: CustomPaint(painter: _CornersPainter())),
                          Center(
                            child: _checking
                                ? const CircularProgressIndicator(color: Colors.white)
                                : const Icon(Icons.qr_code_2, size: 56, color: Colors.white54),
                          ),
                          const Positioned(
                            left: 0,
                            right: 0,
                            bottom: 20,
                            child: Text(
                              'Point at the shop payment QR\n(tap to scan in demo)',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (r != null)
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: r.ok ? const Color(0xFF1E7B34) : t.colorScheme.error, width: 1.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              r.ok ? Icons.verified_user : Icons.gpp_bad,
                              color: r.ok ? const Color(0xFF1E7B34) : t.colorScheme.error,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              r.ok ? 'Registered merchant' : 'Do not pay: QR does not match',
                              style: t.textTheme.titleMedium?.copyWith(
                                color: r.ok ? const Color(0xFF1E7B34) : t.colorScheme.error,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(r.scannedName, style: t.textTheme.titleMedium),
                        Text(
                          r.ok
                              ? '${kShop.area} · Verified by shop owner'
                              : 'Payee ${r.scannedPayee} · expected ${kShop.name}',
                          style: t.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            StatusChip(
                              label: r.nameMatches ? 'Name matches' : 'Name differs',
                              tone: r.nameMatches ? Tone.success : Tone.danger,
                              icon: r.nameMatches ? Icons.check_circle : Icons.cancel,
                            ),
                            StatusChip(
                              label: r.payeeMatches ? 'Payee matches' : 'Payee differs',
                              tone: r.payeeMatches ? Tone.success : Tone.danger,
                              icon: r.payeeMatches ? Icons.check_circle : Icons.cancel,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(onPressed: _checking ? null : _enterCode, child: const Text('Enter code')),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: toneColors(context, Tone.danger).bg,
                        foregroundColor: toneColors(context, Tone.danger).fg,
                      ),
                      onPressed: _report,
                      icon: const Icon(Icons.flag),
                      label: const Text('Report fake QR'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CornersPainter extends CustomPainter {
  const _CornersPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const inset = 36.0, len = 40.0;
    final l = inset, t = inset, r = size.width - inset, b = size.height - inset - 30;
    for (final (x, y, dx, dy) in [(l, t, 1, 1), (r, t, -1, 1), (l, b, 1, -1), (r, b, -1, -1)]) {
      canvas.drawLine(Offset(x, y), Offset(x + dx * len, y), p);
      canvas.drawLine(Offset(x, y), Offset(x, y + dy * len), p);
    }
  }

  @override
  bool shouldRepaint(_CornersPainter old) => false;
}
