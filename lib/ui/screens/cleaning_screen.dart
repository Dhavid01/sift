import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../brand/sift_logo.dart';
import '../../models/junk.dart';
import '../../state/app_state.dart';
import '../../theme/sift_theme.dart';
import '../widgets/ambient_background.dart';
import '../widgets/common.dart';
import 'done_screen.dart';

class CleaningScreen extends StatefulWidget {
  const CleaningScreen({super.key, required this.items});
  final List<JunkItem> items;

  @override
  State<CleaningScreen> createState() => _CleaningScreenState();
}

class _CleaningScreenState extends State<CleaningScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  late final List<Color> _colors = {for (final i in widget.items) i.kind.info.color}.toList();
  late final int _total = widget.items.fold(0, (a, b) => a + b.bytes);
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final s = AppState.read(context);
    final results = await Future.wait([
      s.scanner.clean(widget.items, (p) {
        if (mounted) setState(() => _progress = p);
      }),
      Future<void>.delayed(const Duration(milliseconds: 2600)),
    ]);
    final report = results.first as CleanReport;
    await s.recordClean(report);
    if (!mounted) return;
    setState(() => _progress = 1);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(siftRoute(DoneScreen(report: report)));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = math.min(MediaQuery.sizeOf(context).width - 40, 360.0);
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: AmbientBackground(
          glowB: SiftColors.mint,
          intensity: 1.4,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: size,
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (_, child) => CustomPaint(
                      painter: _VortexPainter(_c.value, _colors.isEmpty ? [SiftColors.lime] : _colors),
                      child: child,
                    ),
                    child: Center(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: _progress),
                        duration: const Duration(milliseconds: 400),
                        builder: (_, v, _) => SizedBox.square(
                          dimension: size * 0.42,
                          child: CustomPaint(
                            painter: _ProgressRing(v),
                            child: const Center(child: SiftMark(size: 64, animate: true)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                const Eyebrow('Sifting', color: SiftColors.lime),
                const SizedBox(height: 10),
                BytesText((_total * _progress).round(), size: 44, duration: const Duration(milliseconds: 400)),
                const SizedBox(height: 6),
                Text('Hang tight, this only takes a moment.', style: SiftText.body(14.5)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressRing extends CustomPainter {
  _ProgressRing(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect.deflate(3), 0, math.pi * 2, false, p..color = Colors.white.withValues(alpha: 0.07));
    canvas.drawArc(
      rect.deflate(3),
      -math.pi / 2,
      math.pi * 2 * v,
      false,
      p
        ..shader = const SweepGradient(colors: [SiftColors.mint, SiftColors.lime, SiftColors.mint])
            .createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_ProgressRing old) => old.v != v;
}

/// Bits of junk spiralling into the sieve.
class _VortexPainter extends CustomPainter {
  _VortexPainter(this.t, this.colors);
  final double t;
  final List<Color> colors;

  static const _n = 70;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    final rnd = math.Random(7);
    for (var i = 0; i < _n; i++) {
      final speed = 0.6 + rnd.nextDouble() * 0.9;
      final offset = rnd.nextDouble();
      final baseAngle = rnd.nextDouble() * math.pi * 2;
      final life = (t * speed + offset) % 1.0;
      final r = maxR * (1 - life) + maxR * 0.2 * life;
      final a = baseAngle + life * math.pi * 1.4;
      final pos = c + Offset(math.cos(a), math.sin(a)) * r;
      final alpha = math.sin(life * math.pi).clamp(0.0, 1.0);
      final w = 3 + rnd.nextDouble() * 7;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(a + math.pi / 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.55), const Radius.circular(2)),
        Paint()..color = colors[i % colors.length].withValues(alpha: alpha * 0.85),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_VortexPainter old) => true;
}
