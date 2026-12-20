import 'dart:async';
import 'dart:io';

import '../../models/device.dart';
import '../../models/junk.dart';
import 'android_scanner.dart';
import 'demo_scanner.dart';
import 'fs_bg.dart';
import 'fs_utils.dart';
import 'ios_scanner.dart';
import 'mac_scanner.dart';
import 'media_scanner.dart';
import 'windows_scanner.dart';

typedef ScanProgress = void Function(JunkKind kind, CategoryResult? result);

class ScanTask {
  const ScanTask(this.kind, this.run);
  final JunkKind kind;
  final Future<CategoryResult> Function() run;
}

/// A permission Sift would like before scanning.
class AccessNeed {
  const AccessNeed({
    required this.title,
    required this.description,
    required this.request,
  });

  final String title;
  final String description;

  /// Returns true if access is granted right away.
  final Future<bool> Function() request;
}

abstract class JunkScanner {
  static JunkScanner forDevice(DeviceProfile device, {DeviceKind? demoAs}) {
    if (device.isDemo) return DemoScanner(demoAs ?? DeviceKind.iphone);
    return switch (device.kind!) {
      DeviceKind.iphone => IosScanner(),
      DeviceKind.android => AndroidScanner(sdk: device.androidSdk ?? 30),
      DeviceKind.mac => MacScanner(),
      DeviceKind.windows => WindowsScanner(),
    };
  }

  /// One task per category, in display order.
  List<ScanTask> buildTasks();

  List<JunkKind> get plannedKinds => [for (final t in buildTasks()) t.kind];

  /// A one-liner shown on home about what this platform allows.
  String? get platformNote => null;

  Future<List<AccessNeed>> pendingAccess() async => const [];

  /// Manual steps to show when access can't be granted with a single system prompt (macOS).
  List<String> get accessSteps => const [];

  /// Called by "Grant access" on a category that came back with needsAccess.
  Future<bool> requestAccess(JunkKind kind) async => false;

  bool get canReveal => false;
  Future<void> reveal(String path) async {}

  Future<ScanResult> scan(ScanProgress onProgress, {bool Function()? cancelled}) async {
    MediaScanner.resetSession();
    final sw = Stopwatch()..start();
    final results = <CategoryResult>[];
    for (final t in buildTasks()) {
      if (cancelled?.call() ?? false) break;
      onProgress(t.kind, null);
      final r = await runTask(t);
      results.add(r);
      onProgress(t.kind, r);
    }
    return ScanResult(categories: results, at: DateTime.now(), took: sw.elapsed);
  }

  Future<CategoryResult> rescan(JunkKind kind) async {
    MediaScanner.resetSession();
    return runTask(buildTasks().firstWhere((t) => t.kind == kind));
  }

  Future<CategoryResult> runTask(ScanTask t) async {
    // Keep each step on screen long enough to read; the work itself is concurrent.
    final minTime = Future<void>.delayed(const Duration(milliseconds: 380));
    CategoryResult r;
    try {
      r = await t.run();
    } catch (e) {
      r = CategoryResult(kind: t.kind, items: const [], note: 'Sift couldn\'t look here this time.');
    }
    await minTime;
    return r;
  }

  Future<CleanReport> clean(List<JunkItem> items, void Function(double progress) onProgress) async {
    final sw = Stopwatch()..start();
    var freed = 0, deleted = 0, failed = 0;
    final media = items.where((i) => i.isMedia).toList();
    final files = items.where((i) => !i.isMedia && i.path != null).toList();
    final total = media.length + files.length;
    var done = 0;

    if (media.isNotEmpty) {
      final gone = await MediaScanner.delete([for (final m in media) m.assetId!]);
      for (final m in media) {
        if (gone.contains(m.assetId)) {
          freed += m.bytes;
          deleted++;
        } else {
          failed++;
        }
      }
      done += media.length;
      onProgress(done / total);
    }

    const chunkSize = 12;
    for (var i = 0; i < files.length; i += chunkSize) {
      final chunk = files.sublist(i, (i + chunkSize).clamp(0, files.length));
      final reqs = [
        for (final f in chunk) DeleteRequest(f.path!, f.bytes, contentsOnly: f.contentsOnly),
      ];
      final out = await bgDelete(reqs);
      freed += out.freed;
      deleted += out.deleted;
      failed += out.failed;
      done += chunk.length;
      onProgress(done / total);
    }
    return CleanReport(freedBytes: freed, deleted: deleted, failed: failed, took: sw.elapsed);
  }

  // Helpers shared by file-system scanners.

  static String home() => Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';

  static String baseName(String path) {
    final parts = path.split(Platform.pathSeparator).where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? path : parts.last;
  }

  static String tildePath(String path) {
    final h = home();
    return h.isNotEmpty && path.startsWith(h) ? '~${path.substring(h.length)}' : path;
  }

  static JunkItem itemFromEntry(
    JunkKind kind,
    FsEntry e, {
    String? title,
    String? detail,
    bool contentsOnly = false,
    bool? preselect,
  }) =>
      JunkItem(
        id: '${kind.name}:${e.path}',
        kind: kind,
        title: title ?? baseName(e.path),
        detail: detail ?? tildePath(e.path),
        bytes: e.bytes,
        path: e.path,
        modified: e.modifiedMs > 0 ? e.modified : null,
        contentsOnly: contentsOnly,
        isDirectory: e.isDir,
        preselect: preselect,
      );
}
