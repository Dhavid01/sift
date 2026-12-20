import 'package:flutter/material.dart';

import '../models/device.dart';
import '../theme/sift_theme.dart';

/// Line-drawn device illustrations used on the device picker and chips.
class DeviceGlyph extends StatelessWidget {
  const DeviceGlyph({
    super.key,
    required this.kind,
    this.size = 64,
    this.color = SiftColors.text,
    this.glow = 0,
  });

  final DeviceKind kind;
  final double size;
  final Color color;

  /// 0..1 lime fill inside the screen.
  final double glow;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _GlyphPainter(kind, color, glow),
      );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.kind, this.color, this.glow);

  final DeviceKind kind;
  final Color color;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.045).clamp(1.2, 4.0)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = color;

    late RRect screen;
    switch (kind) {
      case DeviceKind.iphone:
        screen = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(s / 2, s / 2), width: s * 0.48, height: s * 0.9),
          Radius.circular(s * 0.11),
        );
        _screenFill(canvas, screen);
        canvas.drawRRect(screen, stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(s / 2, s * 0.135), width: s * 0.15, height: s * 0.045),
            Radius.circular(s),
          ),
          fill,
        );
      case DeviceKind.android:
        screen = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(s / 2, s / 2), width: s * 0.5, height: s * 0.9),
          Radius.circular(s * 0.06),
        );
        _screenFill(canvas, screen);
        canvas.drawRRect(screen, stroke);
        canvas.drawCircle(Offset(s / 2, s * 0.13), s * 0.025, fill);
        canvas.drawLine(Offset(s * 0.78, s * 0.3), Offset(s * 0.78, s * 0.42), stroke);
      case DeviceKind.mac:
        screen = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.12, s * 0.2, s * 0.76, s * 0.5),
          Radius.circular(s * 0.04),
        );
        _screenFill(canvas, screen);
        canvas.drawRRect(screen, stroke);
        final base = Path()
          ..moveTo(s * 0.04, s * 0.77)
          ..lineTo(s * 0.96, s * 0.77)
          ..lineTo(s * 0.9, s * 0.82)
          ..lineTo(s * 0.1, s * 0.82)
          ..close();
        canvas.drawPath(base, stroke);
      case DeviceKind.windows:
        // A desktop monitor on a stand.
        screen = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.08, s * 0.16, s * 0.84, s * 0.54),
          Radius.circular(s * 0.035),
        );
        _screenFill(canvas, screen);
        canvas.drawRRect(screen, stroke);
        canvas.drawLine(Offset(s / 2, s * 0.7), Offset(s / 2, s * 0.8), stroke);
        canvas.drawLine(Offset(s * 0.32, s * 0.82), Offset(s * 0.68, s * 0.82), stroke);
    }

    if (glow > 0) {
      // Tiny Sift bars on the screen.
      final c = screen.outerRect.center;
      final w = screen.outerRect.shortestSide;
      final bar = Paint()..color = SiftColors.ink.withValues(alpha: 0.85 * glow);
      for (var i = 0; i < 3; i++) {
        final bw = w * (0.5 - i * 0.14);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c.translate(0, (i - 1) * w * 0.14), width: bw, height: w * 0.08),
            Radius.circular(w),
          ),
          bar,
        );
      }
    }
  }

  void _screenFill(Canvas canvas, RRect r) {
    if (glow <= 0) return;
    canvas.drawRRect(
      r,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            SiftColors.lime.withValues(alpha: glow),
            SiftColors.mint.withValues(alpha: glow * 0.9),
          ],
        ).createShader(r.outerRect),
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.kind != kind || old.color != color || old.glow != glow;
}
