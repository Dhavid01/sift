import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/sift_theme.dart';

enum MarkShape { none, square, squircle }

/// The Sift mark: three sieve layers that narrow as they go down, a drop of
/// "sifted" junk falling through, and a sparkle for the clean result.
class SiftMarkPainter extends CustomPainter {
  const SiftMarkPainter({
    this.shape = MarkShape.squircle,
    this.inset = 0,
    this.progress = 1,
    this.markScale = 1,
  });

  final MarkShape shape;

  /// Fraction of the canvas left empty around the tile (macOS-style icons).
  final double inset;

  /// 0..1 build-in animation.
  final double progress;

  /// Scales the glyph inside the tile (Android adaptive foregrounds need it smaller).
  final double markScale;

  static double _seg(double t, double start, double len) =>
      ((t - start) / len).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    final tile = Rect.fromLTWH(inset * s, inset * s, s * (1 - 2 * inset), s * (1 - 2 * inset));

    if (shape != MarkShape.none) {
      final path = Path();
      if (shape == MarkShape.square) {
        path.addRect(tile);
      } else {
        path.addRRect(RRect.fromRectAndRadius(tile, Radius.circular(tile.width * 0.235)));
      }
      canvas.drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1E2433), Color(0xFF090C12)],
          ).createShader(tile),
      );
      canvas.save();
      canvas.clipPath(path);
      canvas.drawCircle(
        Offset(tile.center.dx, tile.top + tile.height * 0.42),
        tile.width * 0.62,
        Paint()
          ..shader = RadialGradient(colors: [
            SiftColors.lime.withValues(alpha: 0.20 * progress),
            SiftColors.lime.withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(
            center: Offset(tile.center.dx, tile.top + tile.height * 0.42),
            radius: tile.width * 0.62,
          )),
      );
      canvas.restore();
      if (shape == MarkShape.squircle) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1, s * 0.006)
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.02)],
            ).createShader(tile),
        );
      }
    }

    // Glyph area (optionally shrunk around the centre).
    final gw = tile.width * markScale;
    final g = Rect.fromCenter(center: tile.center, width: gw, height: gw);
    Offset at(double x, double y) => Offset(g.left + x * gw, g.top + y * gw);

    const bars = [(0.30, 0.58), (0.445, 0.42), (0.59, 0.26)];
    final barH = gw * 0.092;
    for (var i = 0; i < bars.length; i++) {
      final p = Curves.easeOutBack.transform(_seg(progress, i * 0.14, 0.5));
      if (p <= 0) continue;
      final (y, w) = bars[i];
      final rect = Rect.fromCenter(center: at(0.5, y), width: w * gw * p, height: barH);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(barH / 2)),
        Paint()
          ..shader = LinearGradient(colors: [
            Color.lerp(SiftColors.lime, SiftColors.mint, i * 0.25)!,
            Color.lerp(SiftColors.lime, SiftColors.mint, 0.5 + i * 0.25)!,
          ]).createShader(rect),
      );
    }

    final dp = Curves.easeOutCubic.transform(_seg(progress, 0.5, 0.45));
    if (dp > 0) {
      final fall = (1 - dp) * -0.07 * gw;
      canvas.drawCircle(at(0.5, 0.725).translate(0, fall), gw * 0.042,
          Paint()..color = SiftColors.mint.withValues(alpha: dp));
      canvas.drawCircle(at(0.5, 0.835).translate(0, fall * 1.6), gw * 0.026,
          Paint()..color = SiftColors.mint.withValues(alpha: dp * 0.6));
    }

    final sp = Curves.elasticOut.transform(_seg(progress, 0.62, 0.38));
    if (sp > 0) {
      _star(canvas, at(0.79, 0.175), gw * 0.075 * sp,
          Paint()..color = Colors.white.withValues(alpha: 0.92));
      _star(canvas, at(0.205, 0.64), gw * 0.032 * sp,
          Paint()..color = SiftColors.lime.withValues(alpha: 0.75));
    }
    canvas.restore();
  }

  static void _star(Canvas c, Offset o, double r, Paint p) {
    final k = r * 0.16;
    final path = Path()
      ..moveTo(o.dx, o.dy - r)
      ..quadraticBezierTo(o.dx + k, o.dy - k, o.dx + r, o.dy)
      ..quadraticBezierTo(o.dx + k, o.dy + k, o.dx, o.dy + r)
      ..quadraticBezierTo(o.dx - k, o.dy + k, o.dx - r, o.dy)
      ..quadraticBezierTo(o.dx - k, o.dy - k, o.dx, o.dy - r)
      ..close();
    c.drawPath(path, p);
  }

  @override
  bool shouldRepaint(SiftMarkPainter old) =>
      old.progress != progress || old.shape != shape || old.inset != inset || old.markScale != markScale;
}

class SiftMark extends StatefulWidget {
  const SiftMark({
    super.key,
    this.size = 40,
    this.shape = MarkShape.squircle,
    this.animate = false,
    this.duration = const Duration(milliseconds: 1400),
  });

  final double size;
  final MarkShape shape;
  final bool animate;
  final Duration duration;

  @override
  State<SiftMark> createState() => _SiftMarkState();
}

class _SiftMarkState extends State<SiftMark> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.animate ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(
        size: Size.square(widget.size),
        painter: SiftMarkPainter(shape: widget.shape, progress: _c.value),
      ),
    );
  }
}

class SiftWordmark extends StatelessWidget {
  const SiftWordmark({super.key, this.height = 24});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SiftMark(size: height * 1.35),
        SizedBox(width: height * 0.38),
        Text('sift', style: SiftText.hero(height * 1.15)),
        Container(
          width: height * 0.2,
          height: height * 0.2,
          margin: EdgeInsets.only(left: height * 0.06, top: height * 0.45),
          decoration: const BoxDecoration(color: SiftColors.lime, shape: BoxShape.circle),
        ),
      ],
    );
  }
}
