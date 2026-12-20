import 'dart:io';

import '../../models/junk.dart';
import '../../utils/format.dart';
import '../storage_service.dart';
import '../windows_shell.dart';
import 'fs_bg.dart';
import 'fs_utils.dart';
import 'junk_scanner.dart';

/// Junk in the current user's profile. Nothing here needs administrator rights.
class WindowsScanner extends JunkScanner {
  final Map<String, String> _env = Platform.environment;
  String get _profile => _env['USERPROFILE'] ?? '';
  String get _local => _env['LOCALAPPDATA'] ?? '$_profile\\AppData\\Local';
  String get _temp => _env['TEMP'] ?? '$_local\\Temp';
  String _p(String base, String rel) => '$base\\$rel';

  @override
  List<ScanTask> buildTasks() => [
        ScanTask(JunkKind.tempFiles, _tempFiles),
        ScanTask(JunkKind.systemCache, _caches),
        ScanTask(JunkKind.logs, _logs),
        ScanTask(JunkKind.installers, _installers),
        ScanTask(JunkKind.devJunk, _dev),
        ScanTask(JunkKind.duplicates, _dups),
        ScanTask(JunkKind.largeFiles, _large),
      ];

  @override
  String? get platformNote => 'Sift cleans your own user folders. System-wide caches need an administrator and are left alone.';

  @override
  bool get canReveal => true;

  @override
  Future<void> reveal(String path) => StorageService.reveal(path);

  String _short(String path) {
    for (final (base, label) in [(_local, '%LOCALAPPDATA%'), (_profile, '~')]) {
      if (base.isNotEmpty && path.toLowerCase().startsWith(base.toLowerCase())) {
        return '$label${path.substring(base.length)}';
      }
    }
    return path;
  }

  JunkItem _item(JunkKind kind, FsEntry e, {String? title, bool contentsOnly = false}) =>
      JunkScanner.itemFromEntry(
        kind,
        e,
        title: title,
        detail: e.isDir ? '${_short(e.path)} · ${plural(e.files, 'file')}' : _short(e.path),
        contentsOnly: contentsOnly,
      );

  Future<CategoryResult> _tempFiles() async {
    final found = await bgChildren(_temp, minBytes: 4 * 1024, olderThanMs: daysAgoMs(3));
    return CategoryResult(kind: JunkKind.tempFiles, items: [for (final e in found) _item(JunkKind.tempFiles, e)]);
  }

  /// "C:\Users\me\AppData\Local\Google\Chrome\User Data\Default\Cache" → "Google Chrome · Cache".
  String _cacheTitle(String path) {
    final rel = path.substring(_local.length).split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
    if (rel.length < 2) return JunkScanner.baseName(path);
    const skip = {'user data', 'default', 'packages', 'localcache', 'microsoft', 'windows', 'ac'};
    final app = rel.take(rel.length - 1).where((s) => !skip.contains(s.toLowerCase())).take(2).join(' ');
    return '${app.isEmpty ? rel.first : app} · ${rel.last}';
  }

  Future<CategoryResult> _caches() async {
    final found = await bgNamedDirs(
      _local,
      {'Cache', 'Code Cache', 'GPUCache', 'cache2', 'ShaderCache', 'GrShaderCache', 'DawnCache', 'DawnGraphiteCache', 'INetCache'},
      maxDepth: 6,
      minBytes: 256 * 1024,
    );
    return CategoryResult(
      kind: JunkKind.systemCache,
      items: [for (final e in found) _item(JunkKind.systemCache, e, title: _cacheTitle(e.path), contentsOnly: true)],
      note: 'Close your browsers first: files they have open can\'t be removed.',
    );
  }

  Future<CategoryResult> _logs() async {
    final items = <JunkItem>[];
    for (final (rel, title) in [
      ('CrashDumps', 'Crash dumps'),
      ('Microsoft\\Windows\\WER\\ReportArchive', 'Error reports (sent)'),
      ('Microsoft\\Windows\\WER\\ReportQueue', 'Error reports (queued)'),
    ]) {
      final e = await bgMeasure(_p(_local, rel));
      if (e != null && e.bytes > 0) items.add(_item(JunkKind.logs, e, title: title, contentsOnly: true));
    }
    return CategoryResult(kind: JunkKind.logs, items: items);
  }

  Future<CategoryResult> _installers() async {
    final found = await bgFindExt(
      [_p(_profile, 'Downloads'), _p(_profile, 'Desktop')],
      {'exe', 'msi', 'msix', 'msixbundle', 'appx', 'iso'},
      maxDepth: 3,
    );
    return CategoryResult(kind: JunkKind.installers, items: [for (final e in found) _item(JunkKind.installers, e)]);
  }

  Future<CategoryResult> _dev() async {
    final items = <JunkItem>[];
    String? note;
    final gradleBusy = await WindowsShell.gradleDaemonRunning();
    if (gradleBusy) {
      note = 'Gradle cache skipped: Android Studio or a Gradle build is running. Close it (or run gradlew --stop) and scan again.';
    }
    final singles = {
      _p(_local, 'npm-cache'): 'npm cache',
      _p(_local, 'pip\\cache'): 'pip cache',
      _p(_local, 'Yarn\\Cache'): 'Yarn cache',
      _p(_profile, '.nuget\\packages'): 'NuGet packages',
      if (!gradleBusy) _p(_profile, '.gradle\\caches'): 'Gradle cache',
    };
    for (final MapEntry(:key, :value) in singles.entries) {
      final e = await bgMeasure(key);
      if (e != null && e.bytes > 1024 * 1024) items.add(_item(JunkKind.devJunk, e, title: value, contentsOnly: true));
    }
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return CategoryResult(kind: JunkKind.devJunk, items: items, note: note);
  }

  Future<CategoryResult> _dups() async {
    final found = await bgDuplicates(
      [_p(_profile, 'Downloads'), _p(_profile, 'Desktop'), _p(_profile, 'Documents')],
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
            detail: 'Same as ${JunkScanner.baseName(d.originalPath)} · ${_short(d.entry.path)}',
          ),
      ],
    );
  }

  Future<CategoryResult> _large() async {
    final found = await bgLargeOld(
      [_p(_profile, 'Downloads'), _p(_profile, 'Desktop'), _p(_profile, 'Documents'), _p(_profile, 'Videos')],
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
            detail: 'Last touched ${shortDate(e.modified, withYear: true)} · ${_short(e.path)}',
          ),
      ],
    );
  }
}
