import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../services.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';
import 'qr_scanner.dart';

/// Screen 7: customer checks the shop's payment QR before paying (QR Guard).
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
    // A stronger buzz for a bad QR, for users who cannot see the result.
    result.ok ? HapticFeedback.lightImpact() : HapticFeedback.vibrate();
  }

  Future<void> _scan() async {
    final payload = await scanQr(
      context,
      title: 'Scan shop QR',
      hint: 'Point at the payment QR on the counter',
      testCodes: [for (final q in qrSamples) TestCode(q.label, q.payload)],
    );
    if (payload != null && mounted) await _check(payload);
  }

  Future<void> _enterCode() async {
    final code = await promptForText(
      context,
      title: 'Enter shop code',
      label: 'Code printed under the QR',
      hint: 'e.g. KCM-PR-001',
      action: 'Check',
      capitalization: TextCapitalization.characters,
    );
    if (code != null && code.isNotEmpty) await _check('CODE|$code');
  }

  Future<void> _report() async {
    final r = _result;
    await runAction(
      context,
      () => context.read<ShopCubit>().addIncident(
        title: 'QR mismatch',
        detail: r == null
            ? 'Customer reported a suspicious QR at the counter.'
            : 'Customer scanned payee ${r.scannedPayee} (${r.scannedName}).',
        kind: IncidentKind.qr,
      ),
      done: 'Reported to the shop owner. Do not pay with this QR.',
    );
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
                excludeSemantics: true,
                onTap: _checking ? null : _scan,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _checking ? null : _scan,
                  child: AspectRatio(
                    aspectRatio: 1.1,
                    child: Ink(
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
                              'Point at the shop payment QR\nTap to scan',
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
              if (r == null && !_checking)
                const NoticeBar(
                  text: 'Scan the shop QR before you pay. TrustFlow checks it belongs to the registered shop.',
                  tone: Tone.info,
                  icon: Icons.info_outline,
                ),
              if (r != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: r.ok ? Theme.of(context).colorScheme.primary : t.colorScheme.error,
                        width: 1.5,
                      ),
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
                                color: r.ok ? Theme.of(context).colorScheme.primary : t.colorScheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  r.ok ? 'Registered merchant' : 'Do not pay: QR does not match',
                                  style: t.textTheme.titleMedium?.copyWith(
                                    color: r.ok ? Theme.of(context).colorScheme.primary : t.colorScheme.error,
                                    fontWeight: FontWeight.w700,
                                  ),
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
