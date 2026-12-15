import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../../theme/sift_theme.dart';

/// Slow drifting glows over a faint dot grid. Gives every screen some depth.
class AmbientBackground extends StatefulWidget {
  const AmbientBackground({
    super.key,
    required this.child,
    this.glowA = SiftColors.lime,
    this.glowB = SiftColors.violet,
    this.intensity = 1,
  });

  final Widget child;
  final Color glowA;
  final Color glowB;
  final double intensity;

  @override
  State<AmbientBackground> createState() => _AmbientBackgroundState();
}

class _AmbientBackgroundState extends State<AmbientBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: SiftColors.bg)),
        Positioned.fill(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => CustomPaint(
                painter: _GlowPainter(
                  _c.value,
                  widget.glowA,
                  widget.glowB,
                  widget.intensity,
                ),
              ),
            ),
          ),
        ),
        const Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _DotGrid())),
        ),
        widget.child,
      ],
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.t, this.a, this.b, this.intensity);
  final double t;
  final Color a;
  final Color b;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final ang = t * 2 * math.pi;
    void glow(Offset c, double r, Color color, double alpha) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha * intensity),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    final w = size.width, h = size.height;
    final r = math.max(w, h) * 0.6;
    glow(
      Offset(
        w * (0.15 + 0.1 * math.sin(ang)),
        h * (0.08 + 0.05 * math.cos(ang)),
      ),
      r,
      a,
      0.13,
    );
    glow(
      Offset(
        w * (0.95 + 0.08 * math.cos(ang)),
        h * (0.55 + 0.08 * math.sin(ang)),
      ),
      r * 0.9,
      b,
      0.11,
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.t != t || old.a != a || old.b != b;
}

class _DotGrid extends CustomPainter {
  const _DotGrid();

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 24.0;
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.035)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final pts = <Offset>[
      for (var y = gap / 2; y < size.height; y += gap)
        for (var x = gap / 2; x < size.width; x += gap) Offset(x, y),
    ];
    canvas.drawPoints(PointMode.points, pts, p);
  }

  @override
  bool shouldRepaint(_DotGrid old) => false;
}
