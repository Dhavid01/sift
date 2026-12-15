import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../models/junk.dart';
import '../../utils/format.dart';
import 'fs_bg.dart';
import 'junk_scanner.dart';
import 'media_scanner.dart';

class IosScanner extends JunkScanner {
  @override
  String? get platformNote =>
      'iOS keeps every app in its own sandbox, so Sift focuses on your photo library and its own cache. '
      'Deleted photos sit in Recently Deleted for 30 days.';

  @override
  List<ScanTask> buildTasks() => [
        ScanTask(JunkKind.appCache, _appCache),
        ScanTask(JunkKind.screenshots, MediaScanner.screenshots),
        ScanTask(JunkKind.largeVideos, MediaScanner.largeVideos),
        ScanTask(JunkKind.similarPhotos, MediaScanner.similarPhotos),
      ];

  @override
  Future<bool> requestAccess(JunkKind kind) async {
    MediaScanner.resetSession();
    if (await MediaScanner.ensureAccess()) return true;
    await PhotoManager.openSetting();
    return false;
  }

  Future<CategoryResult> _appCache() async {
    final dirs = <String, String>{
      (await getTemporaryDirectory()).path: 'Temporary files',
      (await getApplicationCacheDirectory()).path: 'Sift cache',
    };
    final items = <JunkItem>[];
    for (final MapEntry(key: path, value: title) in dirs.entries) {
      final e = await bgMeasure(path);
      if (e == null || e.bytes == 0) continue;
      items.add(JunkScanner.itemFromEntry(JunkKind.appCache, e,
          title: title, detail: plural(e.files, 'file'), contentsOnly: true));
    }
    return CategoryResult(kind: JunkKind.appCache, items: items);
  }
}
