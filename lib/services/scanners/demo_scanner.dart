import 'dart:math';

import '../../models/device.dart';
import '../../models/junk.dart';
import '../../utils/format.dart';
import 'junk_scanner.dart';

/// Simulated results for platforms Sift can't clean yet (web, Windows, Linux).
class DemoScanner extends JunkScanner {
  DemoScanner(this.as);
  final DeviceKind as;

  @override
  String? get platformNote => 'Preview mode: results are simulated and nothing is deleted.';

  List<JunkKind> get _kinds => switch (as) {
        DeviceKind.iphone => [JunkKind.appCache, JunkKind.screenshots, JunkKind.largeVideos, JunkKind.similarPhotos],
        DeviceKind.android => [
            JunkKind.appCache, JunkKind.thumbnails, JunkKind.chatCache, JunkKind.chatStatuses, JunkKind.apks, JunkKind.logs, JunkKind.screenshots,
            JunkKind.duplicates, JunkKind.oldDownloads, JunkKind.emptyFolders,
          ],
        DeviceKind.windows => [
            JunkKind.tempFiles, JunkKind.systemCache, JunkKind.logs, JunkKind.installers, JunkKind.devJunk,
            JunkKind.duplicates, JunkKind.largeFiles,
          ],
        DeviceKind.mac => [
            JunkKind.systemCache, JunkKind.logs, JunkKind.trash, JunkKind.installers, JunkKind.devJunk,
            JunkKind.duplicates, JunkKind.largeFiles,
          ],
      };

  static const _names = {
    JunkKind.systemCache: ['Chrome', 'Spotify', 'Slack', 'Figma', 'Homebrew', 'Safari', 'Xcode'],
    JunkKind.appCache: ['Sift cache', 'Temporary files'],
    JunkKind.logs: ['DiagnosticReports', 'install.log', 'Zoom', 'JetBrains', 'crash_2026-11-02.log'],
    JunkKind.trash: ['Old Projects', 'IMG_2231.mov', 'invoice-final-v3.pdf', 'Screen Recording.mov'],
    JunkKind.installers: ['Docker.dmg', 'Figma-arm64.dmg', 'Zoom.pkg', 'AndroidStudio.dmg'],
    JunkKind.devJunk: ['DerivedData · Runner', 'iOS device support · 18.1', 'Gradle cache', 'npm cache'],
    JunkKind.duplicates: ['IMG_4402 (1).jpg', 'Report copy.pdf', 'song.mp3', 'Contract (2).pdf'],
    JunkKind.largeFiles: ['ubuntu-24.04.iso', 'wedding-raw.mov', 'backup-2023.zip'],
    JunkKind.thumbnails: ['DCIM/.thumbnails'],
    JunkKind.tempFiles: ['setup_2231.tmp', 'chrome_installer', 'vs_bootstrapper'],
    JunkKind.chatCache: ['WhatsApp link previews', 'WhatsApp thumbnails', 'WhatsApp deleted media'],
    JunkKind.chatStatuses: ['WhatsApp · Video status', 'WhatsApp · Photo status', 'WhatsApp · Voice status'],
    JunkKind.apks: ['WhatsApp.apk', 'game-mod.xapk', 'Spotify_9.0.apk'],
    JunkKind.oldDownloads: ['movie.mkv', 'presentation.pptx', 'dataset.csv'],
    JunkKind.emptyFolders: ['Telegram/Temp', 'Snapseed', 'Download/old'],
  };

  @override
  List<ScanTask> buildTasks() => [for (final k in _kinds) ScanTask(k, () => _fake(k))];

  Future<CategoryResult> _fake(JunkKind kind) async {
    final rnd = Random(kind.index * 31 + as.index);
    await Future<void>.delayed(Duration(milliseconds: 300 + rnd.nextInt(600)));
    final media = kind.info.isMedia;
    final count = media ? 12 + rnd.nextInt(24) : (_names[kind]?.length ?? 3);
    final items = [
      for (var i = 0; i < count; i++)
        JunkItem(
          id: 'demo:${kind.name}:$i',
          kind: kind,
          title: media ? kind.info.title.replaceAll(RegExp(r's$'), '') : _names[kind]![i % _names[kind]!.length],
          detail: media
              ? shortDate(DateTime.now().subtract(Duration(days: rnd.nextInt(400))))
              : 'Simulated item',
          bytes: kind == JunkKind.emptyFolders
              ? 0
              : (pow(10, 5 + rnd.nextDouble() * (kind == JunkKind.largeVideos ? 4 : 3.4))).toInt(),
          assetId: media ? 'demo:$i' : null,
          path: media ? null : '/demo/$i',
        ),
    ]..sort((a, b) => b.bytes.compareTo(a.bytes));
    return CategoryResult(kind: kind, items: items);
  }

  @override
  Future<CleanReport> clean(List<JunkItem> items, void Function(double progress) onProgress) async {
    for (var i = 1; i <= 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 90));
      onProgress(i / 20);
    }
    return CleanReport(
      freedBytes: items.fold(0, (a, b) => a + b.bytes),
      deleted: items.length,
      failed: 0,
      took: const Duration(seconds: 2),
    );
  }
}
