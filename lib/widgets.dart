import 'dart:math';

import 'package:flutter/material.dart';

import 'models.dart';

enum Tone { success, warning, danger, info, neutral }

/// Background and text colours for status chips. The fixed pairs meet the
/// 4.5:1 contrast target in both light and dark mode.
({Color bg, Color fg}) toneColors(BuildContext context, Tone tone) {
  final s = Theme.of(context).colorScheme;
  return switch (tone) {
    Tone.success => (bg: const Color(0xFFCDEFD6), fg: const Color(0xFF0F5223)),
    Tone.warning => (bg: const Color(0xFFFCE3B0), fg: const Color(0xFF5C3B00)),
    Tone.danger => (bg: const Color(0xFFFADAD7), fg: const Color(0xFF8C1D18)),
    Tone.info => (bg: s.primaryContainer, fg: s.onPrimaryContainer),
    Tone.neutral => (bg: s.surfaceContainerHighest, fg: s.onSurfaceVariant),
  };
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone, this.icon});

  final String label;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: c.fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              style: TextStyle(color: c.fg, fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Status chip for an order, matching the mockups.
StatusChip orderChip(ShopOrder o) {
  if (o.needsApproval) return const StatusChip(label: 'Needs approval', tone: Tone.danger);
  return switch (o.stage) {
    OrderStage.pending => const StatusChip(label: 'Pending', tone: Tone.neutral),
    OrderStage.artwork => const StatusChip(label: 'Artwork', tone: Tone.info),
    OrderStage.printing => const StatusChip(label: 'Printing', tone: Tone.warning),
    OrderStage.ready => const StatusChip(label: 'Ready', tone: Tone.success),
    OrderStage.done => const StatusChip(label: 'Done', tone: Tone.neutral),
  };
}

/// Pending → Artwork → Printing → Ready tracker.
class OrderStepper extends StatelessWidget {
  const OrderStepper({super.key, required this.stage});

  final OrderStage stage;
  static const _labels = ['Pending', 'Artwork', 'Printing', 'Ready'];

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final finished = stage.index >= OrderStage.ready.index;
    final current = stage.index.clamp(0, 3);
    // Line segment j joins step j-1 to step j; coloured once step j is reached.
    Widget line(int j) => Expanded(
      child: (j < 1 || j > 3)
          ? const SizedBox()
          : Container(height: 2, color: finished || j <= current ? s.primary : s.outlineVariant),
    );
    final children = <Widget>[];
    for (var i = 0; i < 4; i++) {
      final done = finished || i < current;
      final isCurrent = !finished && i == current;
      children.add(
        Expanded(
          child: Column(
            children: [
              SizedBox(
                height: 28,
                child: Row(
                  children: [
                    line(i),
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: done ? s.primary : (isCurrent ? s.primaryContainer : s.surfaceContainerHighest),
                        border: isCurrent ? Border.all(color: s.primary, width: 2) : null,
                      ),
                      child: done
                          ? Icon(Icons.check, size: 16, color: s.onPrimary)
                          : Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isCurrent ? s.onPrimaryContainer : s.onSurfaceVariant,
                              ),
                            ),
                    ),
                    line(i + 1),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _labels[i],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
                    color: s.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final label = finished ? 'all steps complete' : 'step ${current + 1} of 4, ${_labels[current]}';
    return Semantics(
      label: 'Order progress: $label',
      excludeSemantics: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: t.colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: t.textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 4),
              Text(
                message!,
                style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// Coloured full-width notice (e.g. "PayPal sandbox mode").
class NoticeBar extends StatelessWidget {
  const NoticeBar({super.key, required this.text, required this.tone, required this.icon});

  final String text;
  final Tone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, size: 20, color: c.fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: c.fg, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// Label on the left, value on the right.
class KeyValueRow extends StatelessWidget {
  const KeyValueRow(this.label, this.value, {super.key, this.bold = false, this.large = false});

  final String label;
  final String value;
  final bool bold;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = (large ? t.titleLarge : t.bodyLarge)?.copyWith(fontWeight: bold ? FontWeight.w700 : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: bold ? style : t.bodyLarge)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// Looks like a QR code, drawn from [data]. It stands in for the real signed
/// verification QR that the Cloud Function generates.
class FakeQr extends StatelessWidget {
  const FakeQr({super.key, required this.data, this.size = 72});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Verification QR code',
    child: Container(
      color: Colors.white,
      padding: const EdgeInsets.all(4),
      child: CustomPaint(size: Size.square(size), painter: _QrPainter(data)),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data);

  final String data;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 21;
    final cell = size.width / n;
    final paint = Paint()..color = Colors.black;
    final rng = Random(data.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0x7fffffff));
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final on = _finder(x, y) ?? rng.nextBool();
        if (on) canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), paint);
      }
    }
  }

  /// Returns the fixed pattern in the three corner squares, or null.
  bool? _finder(int x, int y) {
    for (final (ox, oy) in [(0, 0), (14, 0), (0, 14)]) {
      final lx = x - ox, ly = y - oy;
      if (lx >= -1 && lx <= 7 && ly >= -1 && ly <= 7) {
        if (lx < 0 || ly < 0 || lx > 6 || ly > 6) return false;
        final d = max((lx - 3).abs(), (ly - 3).abs());
        return d == 3 || d <= 1;
      }
    }
    return null;
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}

void showSnack(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}
