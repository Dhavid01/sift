import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/device.dart';
import '../../models/junk.dart';
import '../../state/app_state.dart';
import '../../theme/sift_theme.dart';
import '../../utils/format.dart';
import '../widgets/ambient_background.dart';
import '../widgets/common.dart';

class DoneScreen extends StatefulWidget {
  const DoneScreen({super.key, required this.report});
  final CleanReport report;

  @override
  State<DoneScreen> createState() => _DoneScreenState();
}

class _DoneScreenState extends State<DoneScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _home() => Navigator.of(context).popUntil((r) => r.isFirst);

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final r = widget.report;
    return Scaffold(
      body: AmbientBackground(
        intensity: 1.3,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => CustomPaint(painter: _Confetti(_c.value)),
                ),
              ),
            ),
            SafeArea(
              child: ContentWidth(
                max: 520,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Spacer(flex: 2),
                      AnimatedBuilder(
                        animation: _c,
                        builder: (_, _) => CustomPaint(
                          size: const Size.square(112),
                          painter: _Check(Curves.easeOutCubic.transform((_c.value * 1.8).clamp(0, 1))),
                        ),
                      ),
                      const SizedBox(height: 30),
                      const Eyebrow('You freed', color: SiftColors.lime),
                      const SizedBox(height: 10),
                      BytesText(r.freedBytes, size: 68, color: SiftColors.lime, duration: const Duration(milliseconds: 1600)),
                      const SizedBox(height: 10),
                      Text(
                        '${plural(r.deleted, 'item')} cleared. Your ${(s.chosen ?? s.device.kind)?.label ?? 'device'} says thanks.',
                        style: SiftText.body(15.5),
                        textAlign: TextAlign.center,
                      ),
                      if (r.failed > 0) ...[
                        const SizedBox(height: 10),
                        Pill('${plural(r.failed, 'item')} skipped (in use or protected)',
                            color: SiftColors.amber, icon: Icons.info_outline_rounded),
                      ],
                      const SizedBox(height: 28),
                      if (s.storage != null)
                        SiftCard(
                          child: Row(
                            children: [
                              const IconBubble(icon: Icons.donut_large_rounded, color: SiftColors.mint),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Eyebrow('Free space now'),
                                    const SizedBox(height: 4),
                                    BytesText(s.storage!.free, size: 24),
                                  ],
                                ),
                              ),
                              Text('of ${formatBytes(s.storage!.total)}', style: SiftText.body(13)),
                            ],
                          ),
                        ),
                      const Spacer(flex: 3),
                      SiftButton(label: 'Back home', icon: Icons.home_rounded, onPressed: _home),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Check extends CustomPainter {
  _Check(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(
      c,
      r * (0.8 + 0.2 * v),
      Paint()
        ..color = SiftColors.lime.withValues(alpha: 0.25 * v)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
    );
    canvas.drawCircle(c, r * v, Paint()..shader = SiftColors.limeGradient.createShader(Offset.zero & size));
    if (v < 0.4) return;
    final p = ((v - 0.4) / 0.6).clamp(0.0, 1.0);
    final path = Path()
      ..moveTo(c.dx - r * 0.36, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.08, c.dy + r * 0.3)
      ..lineTo(c.dx + r * 0.4, c.dy - r * 0.26);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * p),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.13
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = SiftColors.ink,
    );
  }

  @override
  bool shouldRepaint(_Check old) => old.v != v;
}

class _Confetti extends CustomPainter {
  _Confetti(this.t);
  final double t;

  static const _colors = [SiftColors.lime, SiftColors.mint, SiftColors.violet, SiftColors.pink, SiftColors.sky, SiftColors.amber];

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    final rnd = math.Random(3);
    final origin = Offset(size.width / 2, size.height * 0.3);
    for (var i = 0; i < 90; i++) {
      final a = -math.pi / 2 + (rnd.nextDouble() - 0.5) * math.pi * 1.6;
      final v = 300 + rnd.nextDouble() * 520;
      final e = Curves.easeOutCubic.transform(t);
      final pos = origin +
          Offset(math.cos(a) * v * e, math.sin(a) * v * e + 520 * t * t);
      final fade = (1 - t).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(t * 10 * (rnd.nextDouble() - 0.5));
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -2, 8, 4), const Radius.circular(1.5)),
        Paint()..color = _colors[i % _colors.length].withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.t != t;
}
