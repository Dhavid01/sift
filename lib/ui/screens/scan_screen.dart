import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/device.dart';
import '../../models/junk.dart';
import '../../state/app_state.dart';
import '../../theme/sift_theme.dart';
import '../../utils/format.dart';
import '../widgets/ambient_background.dart';
import '../widgets/common.dart';
import 'results_screen.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _Blip {
  _Blip(this.angle, this.dist, this.color);
  final double angle;
  final double dist;
  final Color color;
}

class _ScanScreenState extends State<ScanScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();
  final _done = <JunkKind, CategoryResult>{};
  final _blips = <_Blip>[];
  final _rnd = math.Random();
  late List<JunkKind> _kinds;
  JunkKind? _current;
  int _found = 0;
  bool _cancelled = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    final s = AppState.read(context);
    _kinds = s.scanner.plannedKinds;
    _run(s);
  }

  Future<void> _run(AppState s) async {
    final result = await s.scanner.scan((kind, res) {
      if (!mounted) return;
      setState(() {
        if (res == null) {
          _current = kind;
        } else {
          _done[kind] = res;
          _found += res.bytes;
          final n = math.min(res.items.length, 5);
          for (var i = 0; i < n; i++) {
            _blips.add(_Blip(_rnd.nextDouble() * math.pi * 2, 0.45 + _rnd.nextDouble() * 0.5, kind.info.color));
          }
        }
      });
    }, cancelled: () => _cancelled);
    if (_cancelled || !mounted) return;
    s.setScan(result);
    setState(() {
      _finished = true;
      _current = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(siftRoute(const ResultsScreen()));
  }

  @override
  void dispose() {
    _cancelled = true;
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 900;
    final kind = s.chosen ?? s.device.kind ?? DeviceKind.iphone;
    final progress = _kinds.isEmpty ? 1.0 : _done.length / _kinds.length;

    final radar = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: wide ? 380 : math.min(size.width - 60, 300),
          child: AnimatedBuilder(
            animation: _spin,
            builder: (_, child) => CustomPaint(
              painter: _RadarPainter(_spin.value, _blips, _finished),
              child: child,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Eyebrow(_finished ? 'Done' : 'Found so far'),
                  const SizedBox(height: 8),
                  BytesText(_found, size: 32, duration: const Duration(milliseconds: 600)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Text(
            _finished
                ? 'All done. Sorting it out…'
                : _current == null
                    ? 'Warming up…'
                    : 'Looking through ${_current!.info.title.toLowerCase()}…',
            key: ValueKey('$_current$_finished'),
            style: SiftText.body(15, color: SiftColors.text),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: 220,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: progress),
              duration: const Duration(milliseconds: 400),
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
        ),
      ],
    );

    final list = SiftCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          for (final k in _kinds)
            _StepRow(
              kind: k,
              active: _current == k && !_done.containsKey(k),
              result: _done[k],
            ),
        ],
      ),
    );

    return Scaffold(
      body: AmbientBackground(
        glowB: SiftColors.mint,
        child: SafeArea(
          child: ContentWidth(
            max: 1100,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(
                    children: [
                      RoundIconButton(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text('Scanning your ${kind.label}', style: SiftText.title(17)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: wide
                      ? Row(
                          children: [
                            Expanded(child: Center(child: radar)),
                            Expanded(
                              child: Center(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(24),
                                  child: list,
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
                          children: [radar, const SizedBox(height: 30), list],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.kind, required this.active, this.result});
  final JunkKind kind;
  final bool active;
  final CategoryResult? result;

  @override
  Widget build(BuildContext context) {
    final i = kind.info;
    final done = result != null;
    Widget trailing;
    if (active) {
      trailing = const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (done) {
      trailing = result!.needsAccess
          ? const Pill('Needs access', color: SiftColors.amber)
          : Text(
              result!.isEmpty ? 'Clean' : formatBytes(result!.bytes),
              style: SiftText.mono(13.5, color: result!.isEmpty ? SiftColors.mint : SiftColors.text),
            );
    } else {
      trailing = Container(
        width: 6,
        height: 6,
        decoration: const BoxDecoration(color: SiftColors.textFaint, shape: BoxShape.circle),
      );
    }
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: done || active ? 1 : 0.45,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: [
            IconBubble(icon: i.icon, color: i.color, size: 34),
            const SizedBox(width: 12),
            Expanded(child: Text(i.title, style: SiftText.body(14.5, color: SiftColors.text))),
            AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: trailing),
          ],
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.t, this.blips, this.finished);
  final double t;
  final List<_Blip> blips;
  final bool finished;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.07);
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(c, r * i / 4, ring);
    }
    canvas.drawLine(c - Offset(r, 0), c + Offset(r, 0), ring);
    canvas.drawLine(c - Offset(0, r), c + Offset(0, r), ring);

    final a = t * math.pi * 2;
    if (!finished) {
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = SweepGradient(
            colors: [
              SiftColors.lime.withValues(alpha: 0),
              SiftColors.lime.withValues(alpha: 0),
              SiftColors.lime.withValues(alpha: 0.32),
            ],
            stops: const [0, 0.7, 1],
            transform: GradientRotation(a - math.pi * 2),
          ).createShader(rect),
      );
      canvas.drawLine(
        c,
        c + Offset(math.cos(a), math.sin(a)) * r,
        Paint()
          ..color = SiftColors.lime.withValues(alpha: 0.9)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = SiftColors.lime.withValues(alpha: 0.7),
      );
    }

    for (final b in blips) {
      final p = c + Offset(math.cos(b.angle), math.sin(b.angle)) * r * b.dist;
      // Blips glow brighter right after the sweep passes them.
      var since = (a - b.angle) % (math.pi * 2);
      if (since < 0) since += math.pi * 2;
      final glow = finished ? 0.7 : (1 - since / (math.pi * 2)).clamp(0.25, 1.0);
      canvas.drawCircle(
        p,
        9,
        Paint()
          ..color = b.color.withValues(alpha: 0.25 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawCircle(p, 3.2, Paint()..color = b.color.withValues(alpha: glow));
    }

    canvas.drawCircle(c, r * 0.5, Paint()..color = SiftColors.bg.withValues(alpha: 0.88));
    canvas.drawCircle(
      c,
      r * 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white.withValues(alpha: 0.08),
    );
  }

  @override
  bool shouldRepaint(_RadarPainter old) => true;
}
