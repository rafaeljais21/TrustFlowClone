import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The TrustFlow mark: a printer's registration mark (the crosshair printed
/// on every sheet to check the plates line up) with a tick in the middle.
/// "Everything lines up" is the whole idea of the app.
class TrustMark extends StatelessWidget {
  const TrustMark({super.key, this.size = 40, this.color, this.tickColor});

  final double size;
  final Color? color;
  final Color? tickColor;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Semantics(
      label: 'TrustFlow logo',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _MarkPainter(color ?? s.onSurface, tickColor ?? s.primary)),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.ink, this.tick);

  final Color ink;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final stroke = math.max(1.5, r * 0.11);
    final line = Paint()
      ..color = ink
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    // Crosshair arms reach past the ring, as on a real registration mark.
    canvas.drawCircle(c, r * 0.62, line);
    canvas.drawLine(Offset(c.dx, c.dy - r), Offset(c.dx, c.dy - r * 0.36), line);
    canvas.drawLine(Offset(c.dx, c.dy + r * 0.36), Offset(c.dx, c.dy + r), line);
    canvas.drawLine(Offset(c.dx - r, c.dy), Offset(c.dx - r * 0.36, c.dy), line);
    canvas.drawLine(Offset(c.dx + r * 0.36, c.dy), Offset(c.dx + r, c.dy), line);

    final t = Paint()
      ..color = tick
      ..strokeWidth = stroke * 1.25
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - r * 0.27, c.dy + r * 0.01)
        ..lineTo(c.dx - r * 0.07, c.dy + r * 0.2)
        ..lineTo(c.dx + r * 0.29, c.dy - r * 0.2),
      t,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.ink != ink || old.tick != tick;
}

/// Mark plus the name, for headers.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 28, this.color, this.tickColor});

  final double size;
  final Color? color;
  final Color? tickColor;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TrustMark(size: size, color: ink, tickColor: tickColor),
        SizedBox(width: size * 0.32),
        Text(
          'TrustFlow',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: size * 0.78,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: ink,
          ),
        ),
      ],
    );
  }
}

/// A row of short dashes, like the perforation on a till roll. Used to
/// separate the body of a receipt-like card from its totals.
class Perforation extends StatelessWidget {
  const Perforation({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1,
    width: double.infinity,
    child: CustomPaint(painter: _DashPainter(color ?? Theme.of(context).colorScheme.outline)),
  );
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 3.5, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}
