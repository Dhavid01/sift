import 'package:flutter/material.dart';

import '../../brand/sift_logo.dart';
import '../../state/app_state.dart';
import '../../theme/sift_theme.dart';
import '../widgets/ambient_background.dart';
import '../widgets/common.dart';
import 'device_select_screen.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    final state = AppState.read(context);
    await Future.wait([
      if (!state.ready) state.init(),
      Future<void>.delayed(const Duration(milliseconds: 1900)),
    ]);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      siftRoute(state.chosen == null ? const DeviceSelectScreen() : const HomeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AmbientBackground(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SiftMark(size: 112, animate: true),
              const SizedBox(height: 26),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: const Interval(0.35, 1, curve: Curves.easeOutCubic),
                builder: (_, v, child) => Opacity(
                  opacity: v,
                  child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: child),
                ),
                child: Column(
                  children: [
                    Text('sift', style: SiftText.hero(48)),
                    const SizedBox(height: 8),
                    Text('Keep the good stuff. Lose the junk.', style: SiftText.body(15)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
