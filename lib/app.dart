import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'state/app_state.dart';
import 'theme/sift_theme.dart';
import 'ui/screens/splash_screen.dart';

class SiftApp extends StatefulWidget {
  const SiftApp({super.key});

  @override
  State<SiftApp> createState() => _SiftAppState();
}

class _SiftAppState extends State<SiftApp> {
  final _state = AppState();

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMac = !kIsWeb && Platform.isMacOS;
    return AppScope(
      state: _state,
      child: MaterialApp(
        title: 'Sift',
        debugShowCheckedModeBanner: false,
        theme: buildSiftTheme(),
        // On macOS the window has a transparent title bar, so leave room for the traffic lights.
        builder: (context, child) {
          if (!isMac) return child!;
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(padding: mq.padding.copyWith(top: mq.padding.top + 28)),
            child: child!,
          );
        },
        home: const SplashScreen(),
      ),
    );
  }
}
