import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/storage_service.dart';
import '../../theme/sift_theme.dart';
import '../../utils/format.dart';
import 'common.dart';

/// A 270° gauge of used storage with tick marks, free space in the middle.
class StorageRing extends StatelessWidget {
  const StorageRing({super.key, required this.info, this.size = 280});

  final StorageInfo? info;
  final double size;

  @override
  Widget build(BuildContext context) {
    final frac = info?.usedFraction ?? 0;
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: frac),
        duration: const Duration(milliseconds: 1400),
        curve: Curves.easeOutExpo,
        builder: (_, v, _) => CustomPaint(
          painter: _RingPainter(v),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Eyebrow('Free space'),
                const SizedBox(height: 10),
                if (info == null)
                  Text('—', style: SiftText.hero(size * 0.2))
                else
                  BytesText(info!.free, size: size * 0.19),
                const SizedBox(height: 8),
                Text(
                  info == null ? 'Storage unavailable' : 'of ${formatBytes(info!.total)}',
                  style: SiftText.body(14),
                ),
                const SizedBox(height: 14),
                if (info != null)
                  Pill(
                    '${(v * 100).round()}% used',
                    color: frac > 0.85 ? SiftColors.coral : SiftColors.lime,
                    icon: frac > 0.85 ? Icons.warning_amber_rounded : Icons.circle,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v);
  final double v;

  static const _start = math.pi * 0.75;
  static const _sweep = math.pi * 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final stroke = r * 0.11;
    final arcRect = Rect.fromCircle(center: c, radius: r - stroke / 2 - r * 0.08);

    // Ticks
    final tick = Paint()
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    const n = 54;
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      final a = _start + _sweep * t;
      final lit = t <= v;
      tick.color = lit ? SiftColors.lime.withValues(alpha: 0.55) : Colors.white.withValues(alpha: 0.1);
      final long = i % 6 == 0;
      final r1 = r - (long ? r * 0.05 : r * 0.03);
      canvas.drawLine(
        c + Offset(math.cos(a), math.sin(a)) * r1,
        c + Offset(math.cos(a), math.sin(a)) * r,
        tick,
      );
    }

    // Track
    canvas.drawArc(
      arcRect,
      _start,
      _sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.06),
    );

    if (v <= 0) return;
    final sweep = _sweep * v;
    final grad = SweepGradient(
      startAngle: _start,
      endAngle: _start + _sweep,
      colors: const [SiftColors.mint, SiftColors.lime, SiftColors.amber, SiftColors.coral],
      stops: const [0, 0.55, 0.82, 1],
      transform: const GradientRotation(0),
    );
    // Glow
    canvas.drawArc(
      arcRect,
      _start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 1.6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14)
        ..shader = grad.createShader(arcRect)
        ..color = Colors.white.withValues(alpha: 0.35),
    );
    canvas.drawArc(
      arcRect,
      _start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = grad.createShader(arcRect),
    );
    // Head dot
    final a = _start + sweep;
    final head = c + Offset(math.cos(a), math.sin(a)) * arcRect.width / 2;
    canvas.drawCircle(head, stroke * 0.32, Paint()..color = SiftColors.ink);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.v != v;
}
