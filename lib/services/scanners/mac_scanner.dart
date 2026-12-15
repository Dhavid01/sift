import 'dart:io';

import '../../models/junk.dart';
import '../../utils/format.dart';
import '../storage_service.dart';
import 'fs_bg.dart';
import 'fs_utils.dart';
import 'junk_scanner.dart';

class MacScanner extends JunkScanner {
  final String _h = JunkScanner.home();
  String _p(String rel) => '$_h/$rel';

  @override
  List<ScanTask> buildTasks() => [
        ScanTask(JunkKind.systemCache, _caches),
        ScanTask(JunkKind.logs, _logs),
        ScanTask(JunkKind.trash, _trash),
        ScanTask(JunkKind.tempFiles, _temp),
        ScanTask(JunkKind.installers, _installers),
        ScanTask(JunkKind.devJunk, _dev),
        ScanTask(JunkKind.duplicates, _dups),
        ScanTask(JunkKind.largeFiles, _large),
      ];

  @override
  bool get canReveal => true;

  @override
  Future<void> reveal(String path) => StorageService.reveal(path);

  @override
  List<String> get accessSteps => const [
        'Sift opens System Settings › Privacy & Security › Full Disk Access, plus a Finder window with Sift.app selected.',
        'macOS never adds apps to this list by itself. Drag Sift from the Finder window into the list, or click + below the list and choose Sift.',
        'Turn on the switch next to Sift.',
        'If macOS offers to "Quit & Reopen" Sift, accept it, then scan again. Otherwise just come back here and Sift checks again.',
      ];

  /// True while a Gradle or Kotlin compile daemon is alive. They keep files in
  /// ~/.gradle/caches open, and clearing it under them breaks the next build.
  static Future<bool> gradleDaemonRunning() async {
    try {
      final r = await Process.run('pgrep', ['-f', 'GradleDaemon|KotlinCompileDaemon']);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasFullDiskAccess() => bgCanList(_p('.Trash'));

  @override
  Future<List<AccessNeed>> pendingAccess() async {
    if (await hasFullDiskAccess()) return const [];
    return [
      AccessNeed(
        title: 'Full Disk Access',
        description: 'Optional. Lets Sift look inside your Trash.',
        request: () async {
          await StorageService.openFullDiskAccess();
          return hasFullDiskAccess();
        },
      ),
    ];
  }

  @override
  Future<bool> requestAccess(JunkKind kind) async {
    await StorageService.openFullDiskAccess();
    return false;
  }

  static const _vendorWords = {'com', 'org', 'net', 'io', 'app', 'dev', 'co', 'us', 'de', 'uk'};
  static const _genericWords = {
    'client', 'app', 'helper', 'desktop', 'mac', 'macos', 'osx', 'shipit', 'agent', 'main', 'browser',
  };

  /// "com.spotify.client" → "Spotify", "com.google.Chrome" → "Chrome".
  static String prettyName(String raw) {
    if (!raw.contains('.') || raw.contains(' ')) return raw;
    var parts = raw.split('.').where((s) => s.isNotEmpty).toList();
    if (parts.length > 1 && _vendorWords.contains(parts.first.toLowerCase())) parts = parts.sublist(1);
    final meaningful = parts.where((p) => !_genericWords.contains(p.toLowerCase())).toList();
    final pick = meaningful.isEmpty ? parts.last : meaningful.last;
    if (pick.isEmpty) return raw;
    return pick[0].toUpperCase() + pick.substring(1);
  }

  JunkItem _dirItem(JunkKind kind, FsEntry e, {String? title, bool contentsOnly = true}) {
    final detail = e.isDir
        ? '${JunkScanner.tildePath(e.path)} · ${plural(e.files, 'file')}'
        : JunkScanner.tildePath(e.path);
    return JunkScanner.itemFromEntry(kind, e,
        title: title, detail: detail, contentsOnly: e.isDir && contentsOnly);
  }

  Future<CategoryResult> _caches() async {
    final entries = await bgChildren(_p('Library/Caches'), minBytes: 256 * 1024);
    return CategoryResult(
      kind: JunkKind.systemCache,
      items: [
        for (final e in entries)
          _dirItem(JunkKind.systemCache, e, title: prettyName(JunkScanner.baseName(e.path))),
      ],
    );
  }

  Future<CategoryResult> _logs() async {
    final entries = await bgChildren(_p('Library/Logs'), minBytes: 1);
    return CategoryResult(
      kind: JunkKind.logs,
      items: [for (final e in entries) _dirItem(JunkKind.logs, e, title: prettyName(JunkScanner.baseName(e.path)))],
    );
  }

  Future<CategoryResult> _trash() async {
    final path = _p('.Trash');
    if (!await bgCanList(path)) {
      return const CategoryResult(
        kind: JunkKind.trash,
        items: [],
        needsAccess: true,
        note: 'macOS hides the Trash unless Sift has Full Disk Access.',
      );
    }
    final entries = await bgChildren(path);
    return CategoryResult(
      kind: JunkKind.trash,
      items: [for (final e in entries) _dirItem(JunkKind.trash, e, contentsOnly: false)],
    );
  }

  Future<CategoryResult> _temp() async {
    final entries = await bgChildren(
      Directory.systemTemp.path,
      minBytes: 4 * 1024,
      olderThanMs: daysAgoMs(3),
      // macOS services keep their scratch folders here; they're not ours to remove.
      excludePrefixes: {'com.apple.'},
    );
    return CategoryResult(
      kind: JunkKind.tempFiles,
      items: [for (final e in entries) _dirItem(JunkKind.tempFiles, e, contentsOnly: false)],
    );
  }

  Future<CategoryResult> _installers() async {
    final found = await bgFindExt(
      [_p('Downloads'), _p('Desktop')],
      {'dmg', 'pkg', 'mpkg', 'iso', 'xip'},
      maxDepth: 3,
    );
    return CategoryResult(
      kind: JunkKind.installers,
      items: [for (final e in found) _dirItem(JunkKind.installers, e)],
    );
  }

  Future<CategoryResult> _dev() async {
    final items = <JunkItem>[];
    final hash = RegExp(r'-[a-z]{20,}$');

    for (final e in await bgChildren(_p('Library/Developer/Xcode/DerivedData'), minBytes: 1024 * 1024)) {
      final name = JunkScanner.baseName(e.path).replaceAll(hash, '');
      items.add(_dirItem(JunkKind.devJunk, e, title: 'DerivedData · $name', contentsOnly: false));
    }
    for (final os in ['iOS', 'watchOS', 'tvOS', 'visionOS']) {
      for (final e in await bgChildren(_p('Library/Developer/Xcode/$os DeviceSupport'), minBytes: 1024 * 1024)) {
        items.add(_dirItem(JunkKind.devJunk, e,
            title: '$os device support · ${JunkScanner.baseName(e.path)}', contentsOnly: false));
      }
    }
    String? note;
    final gradleBusy = await gradleDaemonRunning();
    if (gradleBusy) {
      note = 'Gradle cache skipped: Android Studio or a Gradle build is running. Close it (or run ./gradlew --stop) and scan again.';
    }
    final singles = {
      'Library/Developer/CoreSimulator/Caches': 'Simulator caches',
      if (!gradleBusy) '.gradle/caches': 'Gradle cache',
      '.npm/_cacache': 'npm cache',
      'Library/Caches/Yarn': 'Yarn cache',
    };
    for (final MapEntry(:key, :value) in singles.entries) {
      final e = await bgMeasure(_p(key));
      if (e != null && e.bytes > 1024 * 1024) items.add(_dirItem(JunkKind.devJunk, e, title: value));
    }
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return CategoryResult(kind: JunkKind.devJunk, items: items, note: note);
  }

  Future<CategoryResult> _dups() async {
    final found = await bgDuplicates(
      [_p('Downloads'), _p('Desktop'), _p('Documents')],
      minBytes: 1000 * 1000,
      maxDepth: 6,
    );
    return CategoryResult(
      kind: JunkKind.duplicates,
      items: [
        for (final d in found)
          JunkScanner.itemFromEntry(
            JunkKind.duplicates,
            d.entry,
            detail: 'Same as ${JunkScanner.baseName(d.originalPath)} · ${JunkScanner.tildePath(d.entry.path)}',
          ),
      ],
    );
  }

  Future<CategoryResult> _large() async {
    final found = await bgLargeOld(
      [_p('Downloads'), _p('Desktop'), _p('Documents'), _p('Movies')],
      minBytes: 200 * 1000 * 1000,
      olderThanMs: daysAgoMs(90),
      maxDepth: 6,
    );
    return CategoryResult(
      kind: JunkKind.largeFiles,
      items: [
        for (final e in found)
          JunkScanner.itemFromEntry(
            JunkKind.largeFiles,
            e,
            detail: 'Last touched ${shortDate(e.modified, withYear: true)} · ${JunkScanner.tildePath(e.path)}',
          ),
      ],
    );
  }
}
