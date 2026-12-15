// Renders the Sift mark to PNGs used for app icons.
// Run: flutter test tool/export_icons_test.dart && dart run flutter_launcher_icons
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift/brand/sift_logo.dart';

Future<void> _render(String path, SiftMarkPainter painter, {int size = 1024}) async {
  final rec = ui.PictureRecorder();
  painter.paint(Canvas(rec), Size(size.toDouble(), size.toDouble()));
  final img = await rec.endRecording().toImage(size, size);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  test('export brand icons', () async {
    // iOS / Android legacy / web: full-bleed square, the OS rounds it.
    await _render('assets/branding/icon_square.png', const SiftMarkPainter(shape: MarkShape.square));
    // macOS: Big Sur grid, 824px rounded tile inside a 1024 canvas.
    await _render('assets/branding/icon_macos.png', const SiftMarkPainter(inset: 100 / 1024));
    // Android adaptive foreground: glyph only, inside the 66% safe zone.
    await _render('assets/branding/icon_foreground.png',
        const SiftMarkPainter(shape: MarkShape.none, markScale: 0.62));
    // In-app / marketing logo with transparent corners.
    await _render('assets/branding/logo.png', const SiftMarkPainter());
  });
}
