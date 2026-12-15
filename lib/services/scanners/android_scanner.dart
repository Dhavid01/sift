import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../models/junk.dart';
import '../../utils/format.dart';
import '../storage_service.dart';
import 'chat_apps.dart';
import 'fs_bg.dart';
import 'fs_utils.dart';
import 'junk_scanner.dart';
import 'media_scanner.dart';

class AndroidScanner extends JunkScanner {
  AndroidScanner({required this.sdk});

  final int sdk;
  String? _root;

  Future<String> _r() async => _root ??= await StorageService.externalRoot() ?? '/storage/emulated/0';

  @override
  String? get platformNote =>
      'Android keeps other apps\' private caches locked. To clear those, use Settings › Apps › Storage.';

  @override
  List<ScanTask> buildTasks() => [
        ScanTask(JunkKind.appCache, _appCache),
        ScanTask(JunkKind.thumbnails, () => _files(JunkKind.thumbnails, _thumbs)),
        ScanTask(JunkKind.chatCache, () => _files(JunkKind.chatCache, _chatCache)),
        ScanTask(JunkKind.chatStatuses, () => _files(JunkKind.chatStatuses, _chatStatuses)),
        ScanTask(JunkKind.apks, () => _files(JunkKind.apks, _apks)),
        ScanTask(JunkKind.logs, () => _files(JunkKind.logs, _logs)),
        ScanTask(JunkKind.screenshots, MediaScanner.screenshots),
        ScanTask(JunkKind.largeVideos, MediaScanner.largeVideos),
        ScanTask(JunkKind.similarPhotos, MediaScanner.similarPhotos),
        ScanTask(JunkKind.duplicates, () => _files(JunkKind.duplicates, _dups)),
        ScanTask(JunkKind.oldDownloads, () => _files(JunkKind.oldDownloads, _oldDownloads)),
        ScanTask(JunkKind.emptyFolders, () => _files(JunkKind.emptyFolders, _empty)),
      ];

  @override
  Future<List<AccessNeed>> pendingAccess() async {
    if (await StorageService.hasAllFilesAccess()) return const [];
    return [
      AccessNeed(
        title: 'All files access',
        description: 'Lets Sift find APKs, duplicates, old downloads and empty folders across your storage.',
        request: StorageService.requestAllFilesAccess,
      ),
    ];
  }

  @override
  Future<bool> requestAccess(JunkKind kind) async {
    if (kind.info.isMedia) {
      MediaScanner.resetSession();
      if (await MediaScanner.ensureAccess()) return true;
      await PhotoManager.openSetting();
      return false;
    }
    return StorageService.requestAllFilesAccess();
  }

  Future<CategoryResult> _files(JunkKind kind, Future<List<JunkItem>> Function(String root) run) async {
    if (!await StorageService.hasAllFilesAccess()) {
      return CategoryResult(
        kind: kind,
        items: const [],
        needsAccess: true,
        note: 'Turn on "All files access" so Sift can look here.',
      );
    }
    return CategoryResult(kind: kind, items: await run(await _r()));
  }

  Future<CategoryResult> _appCache() async {
    final dirs = <String>{
      (await getTemporaryDirectory()).path,
      (await getApplicationCacheDirectory()).path,
      for (final d in (await getExternalCacheDirectories()) ?? const []) d.path,
    };
    final items = <JunkItem>[];
    var i = 0;
    for (final d in dirs) {
      final e = await bgMeasure(d);
      if (e == null || e.bytes == 0) continue;
      items.add(JunkScanner.itemFromEntry(
        JunkKind.appCache,
        e,
        title: i++ == 0 ? 'Sift cache' : 'Cached files',
        detail: plural(e.files, 'file'),
        contentsOnly: true,
      ));
    }
    return CategoryResult(kind: JunkKind.appCache, items: items);
  }

  Future<List<JunkItem>> _thumbs(String r) async {
    final items = <JunkItem>[];
    for (final rel in ['DCIM/.thumbnails', 'Pictures/.thumbnails', 'Movies/.thumbnails', 'Music/.thumbnails']) {
      final e = await bgMeasure('$r/$rel');
      if (e == null || e.bytes == 0) continue;
      items.add(JunkScanner.itemFromEntry(JunkKind.thumbnails, e,
          title: rel, detail: plural(e.files, 'preview'), contentsOnly: true));
    }
    return items;
  }

  Future<List<JunkItem>> _chatCache(String r) async {
    final items = <JunkItem>[];
    for (final (app, rel) in ChatApps.mediaRoots) {
      for (final MapEntry(key: folder, value: what) in ChatApps.cacheFolders.entries) {
        final e = await bgMeasure('$r/$rel/$folder');
        if (e == null || e.bytes == 0) continue;
        items.add(JunkScanner.itemFromEntry(JunkKind.chatCache, e,
            title: '$app $what', detail: '${plural(e.files, 'file')} · ${_rel(e.path, r)}', contentsOnly: true));
      }
    }
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return items;
  }

  Future<List<JunkItem>> _chatStatuses(String r) async {
    final now = DateTime.now();
    final items = <JunkItem>[];
    for (final (app, rel) in ChatApps.mediaRoots) {
      final found = await bgChildren('$r/$rel/${ChatApps.statusFolder}', exclude: {'.nomedia'});
      for (final e in found) {
        if (!e.isDir) items.add(ChatApps.statusItem(e, app, now));
      }
    }
    items.sort(ChatApps.compareStatuses);
    return items;
  }

  Future<List<JunkItem>> _apks(String r) async {
    final found = await bgFindExt([r], {'apk', 'apks', 'xapk', 'apkm'}, maxDepth: 5, skipPaths: {'$r/Android'});
    return [for (final e in found) _fileItem(JunkKind.apks, e, r)];
  }

  Future<List<JunkItem>> _logs(String r) async {
    final found = await bgFindExt([r], {'log', 'tmp', 'temp', 'bak', 'dmp', 'trace'},
        maxDepth: 6, skipPaths: {'$r/Android'});
    return [for (final e in found) _fileItem(JunkKind.logs, e, r)];
  }

  Future<List<JunkItem>> _dups(String r) async {
    final found = await bgDuplicates(
      [
        '$r/Download', '$r/Documents', '$r/Music', '$r/Pictures', '$r/Movies',
        '$r/Android/media/com.whatsapp/WhatsApp/Media',
      ],
      minBytes: 256 * 1024,
      maxDepth: 6,
    );
    return [
      for (final d in found)
        JunkScanner.itemFromEntry(
          JunkKind.duplicates,
          d.entry,
          detail: 'Same as ${JunkScanner.baseName(d.originalPath)} · ${_rel(d.entry.path, r)}',
        ),
    ];
  }

  Future<List<JunkItem>> _oldDownloads(String r) async {
    final found = await bgLargeOld(['$r/Download'], minBytes: 5 * 1000 * 1000, olderThanMs: daysAgoMs(60), maxDepth: 3);
    return [
      for (final e in found)
        JunkScanner.itemFromEntry(JunkKind.oldDownloads, e,
            detail: 'Untouched since ${shortDate(e.modified, withYear: true)}'),
    ];
  }

  Future<List<JunkItem>> _empty(String r) async {
    const keep = [
      'Download', 'Documents', 'DCIM', 'Pictures', 'Music', 'Movies', 'Alarms', 'Notifications',
      'Ringtones', 'Podcasts', 'Audiobooks', 'Recordings', 'Android',
    ];
    final found = await bgEmptyDirs([r], maxDepth: 5, protectedPaths: {for (final k in keep) '$r/$k'}, skipPaths: {'$r/Android'});
    return [
      for (final e in found)
        JunkScanner.itemFromEntry(JunkKind.emptyFolders, e, detail: _rel(e.path, r)),
    ];
  }

  JunkItem _fileItem(JunkKind kind, FsEntry e, String r) =>
      JunkScanner.itemFromEntry(kind, e, detail: _rel(e.path, r));

  static String _rel(String path, String r) => path.startsWith(r) ? 'Storage${path.substring(r.length)}' : path;
}
