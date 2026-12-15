// Renders key screens to PNG for a quick visual check (demo data, real fonts).
// Run: flutter test tool/screenshots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift/models/device.dart';
import 'package:sift/services/scanners/demo_scanner.dart';
import 'package:sift/services/storage_service.dart';
import 'package:sift/state/app_state.dart';
import 'package:sift/theme/sift_theme.dart';
import 'package:sift/models/junk.dart';
import 'package:sift/ui/screens/device_select_screen.dart';
import 'package:sift/ui/screens/done_screen.dart';
import 'package:sift/ui/screens/scan_screen.dart';
import 'package:sift/ui/screens/home_screen.dart';
import 'package:sift/ui/screens/results_screen.dart';

Future<void> _fonts() async {
  final families = {
    'Geist': ['Geist-Light', 'Geist-Regular', 'Geist-Medium', 'Geist-SemiBold'],
    'Naira': ['Naira-Light', 'Naira-Regular', 'Naira-Medium', 'Naira-SemiBold'],
    'GeistMono': ['GeistMono-Regular', 'GeistMono-Medium'],
  };
  for (final MapEntry(:key, :value) in families.entries) {
    final loader = FontLoader(key);
    for (final f in value) {
      final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
  final mi = FontLoader('MaterialIcons');
  final iconPath =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/Users/dave/Development/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  if (File(iconPath).existsSync()) {
    mi.addFont(
      Future.value(ByteData.view(File(iconPath).readAsBytesSync().buffer)),
    );
    await mi.load();
  }
}

AppState _state(DeviceKind kind) {
  final s = AppState()
    ..device = DeviceProfile(
      kind: kind,
      name: 'Dave\'s ${kind.label}',
      model: kind == DeviceKind.mac ? 'MacBook Pro' : 'iPhone 16 Pro',
      os: 'macOS 26.4',
    )
    ..scanner = DemoScanner(kind)
    ..storage = const StorageInfo(total: 256000000000, free: 41800000000)
    ..chosen = kind
    ..ready = true;
  return s;
}

Future<void> _shot(
  WidgetTester t,
  AppState s,
  Widget page,
  String name,
  Size size,
) async {
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  final key = GlobalKey();
  await t.pumpWidget(
    AppScope(
      state: s,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildSiftTheme(),
        home: RepaintBoundary(key: key, child: page),
      ),
    ),
  );
  await t.pump(const Duration(seconds: 3));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('build/screens/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_fonts);
  const phone = Size(393, 852);
  const mac = Size(1120, 760);

  testWidgets('screens', (t) async {
    final s = _state(DeviceKind.iphone);
    await _shot(t, s, const DeviceSelectScreen(), 'device_select', phone);
    await _shot(t, s, const HomeScreen(), 'home', phone);
    final scan = await t.runAsync(() => s.scanner.scan((_, _) {}));
    s.setScan(scan!);
    await _shot(t, s, const ResultsScreen(), 'results', phone);

    final m = _state(DeviceKind.mac);
    await _shot(t, m, const HomeScreen(), 'home_mac', mac);
    final ms = await t.runAsync(() => m.scanner.scan((_, _) {}));
    m.setScan(ms!);
    await _shot(t, m, const ResultsScreen(), 'results_mac', mac);
  });

  testWidgets('flow screens', (t) async {
    final s = _state(DeviceKind.iphone);
    await _shot(t, s, const ScanScreen(), 'scan', phone);
    final scan = await t.runAsync(() => s.scanner.scan((_, _) {}));
    s.setScan(scan!);
    await _shot(t, s, const ResultsScreen(), 'results_expanded', phone);
    await t.tap(find.text('Large videos').last);
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Screenshots').last);
    await t.pump(const Duration(seconds: 1));
    final key = find.byType(RepaintBoundary).first;
    final boundary = t.renderObject<RenderRepaintBoundary>(key);
    await t.runAsync(() async {
      final img = await boundary.toImage(pixelRatio: 1.5);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('build/screens/results_expanded.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
    });
    await _shot(
      t,
      s,
      const DoneScreen(
        report: CleanReport(
          freedBytes: 2400000000,
          deleted: 48,
          failed: 2,
          took: Duration(seconds: 3),
        ),
      ),
      'done',
      phone,
    );
  });
}
