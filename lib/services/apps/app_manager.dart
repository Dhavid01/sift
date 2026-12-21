import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import '../../models/device.dart';
import '../../models/installed_app.dart';
import '../scanners/fs_bg.dart';
import '../scanners/fs_utils.dart';
import '../scanners/junk_scanner.dart';
import '../storage_service.dart';
import 'app_files.dart';
import 'apps_bridge.dart';
import 'windows_app_manager.dart';

/// Lists installed apps and uninstalls them along with their files.
abstract class AppManager {
  /// Null where Sift can't uninstall apps (iOS doesn't allow it).
  static AppManager? forDevice(DeviceProfile device, {DeviceKind? demoAs}) {
    if (device.isDemo) return demoAs == DeviceKind.iphone ? null : DemoAppManager(demoAs ?? DeviceKind.mac);
    return switch (device.kind!) {
      DeviceKind.mac => MacAppManager(),
      DeviceKind.android => AndroidAppManager(),
      DeviceKind.windows => WindowsAppManager(),
      DeviceKind.iphone => null,
    };
  }

  /// One line under the list about how removal works here.
  String get howItWorks;
  String get trashName => 'Trash';
  bool get canReveal => false;
  bool get isDemo => false;

  Future<List<InstalledApp>> listApps();
  Future<int> measure(InstalledApp app) async => app.bytes ?? 0;
  Future<Uint8List?> icon(InstalledApp app);
  Future<AppFiles> findFiles(InstalledApp app);
  Future<bool> isRunning(InstalledApp app) async => false;
  Future<void> quit(InstalledApp app) async {}
  Future<void> fixProblem() async {}

  /// Removes the app first, and its picked files only once the app is gone.
  Future<UninstallReport> uninstall(InstalledApp app, List<AppFile> picked);
}

class MacAppManager extends AppManager {
  Set<String> _allIds = {};

  @override
  String get howItWorks => 'Apps and their files go to the Trash, so you can put them back until you empty it.';

  @override
  bool get canReveal => true;

  @override
  Future<List<InstalledApp>> listApps() async {
    final self = await StorageService.appPath();
    final raw = await AppsBridge.listApps();
    _allIds = {for (final m in raw) m['id'] as String};
    final apps = <InstalledApp>[];
    for (final m in raw) {
      final id = m['id'] as String;
      final path = m['path'] as String;
      // Apple's own apps are part of macOS, and Sift shouldn't remove itself.
      if (id.startsWith('com.apple.') || path == self) continue;
      apps.add(InstalledApp(
        id: id,
        name: m['fileName'] as String,
        version: (m['version'] as String?) ?? '',
        path: path,
        matchNames: [m['fileName'] as String, if (m['bundleName'] is String) m['bundleName'] as String],
      ));
    }
    apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return apps;
  }

  @override
  Future<int> measure(InstalledApp app) async {
    final p = app.path!;
    return Isolate.run(() => dirStats(p).$1);
  }

  @override
  Future<Uint8List?> icon(InstalledApp app) => AppsBridge.icon(app.path!);

  @override
  Future<AppFiles> findFiles(InstalledApp app) async {
    final home = JunkScanner.home();
    final id = app.id, names = app.matchNames, others = _allIds;
    final bytes = app.bytes ?? await measure(app);
    final found = await Isolate.run(() => macAppFiles(home, id, names, others));
    return AppFiles([
      AppFile(
        id: app.path!,
        path: app.path,
        label: '${app.name}.app',
        group: AppFileGroup.app,
        bytes: bytes,
        isDirectory: true,
        locked: true,
      ),
      ...found,
    ]);
  }

  @override
  Future<bool> isRunning(InstalledApp app) async => (await AppsBridge.runningApps()).contains(app.id);

  @override
  Future<void> quit(InstalledApp app) async {
    await AppsBridge.quitApp(app.id);
    for (var i = 0; i < 20 && await isRunning(app); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  @override
  Future<void> fixProblem() => AppsBridge.openAppManagement();

  @override
  Future<UninstallReport> uninstall(InstalledApp app, List<AppFile> picked) async {
    final bundle = app.path!;
    switch (await AppsBridge.trashApp(bundle, app.name)) {
      case 'trashed':
        break;
      case 'cancelled':
        return UninstallReport(
          appRemoved: false,
          problem: '${app.name} came from the App Store or an installer, so macOS needs your password to remove it. '
              'Nothing was touched.',
        );
      case 'blocked':
        return UninstallReport(
          appRemoved: false,
          problem: 'macOS stopped Sift from moving ${app.name} to the Trash. '
              'Turn Sift on under System Settings › Privacy & Security › App Management, then try again.',
          canFix: true,
        );
      default:
        return UninstallReport(
          appRemoved: false,
          problem: "Sift couldn't move ${app.name} to the Trash. You can drag it to the Trash in Finder instead.",
        );
    }
    final rest = [for (final f in picked) if (!f.locked && f.path != null) f];
    final trashed = await AppsBridge.trash([for (final f in rest) f.path!]);
    final appBytes = picked.where((f) => f.locked).fold(0, (a, f) => a + f.bytes);
    final fileBytes = rest.where((f) => trashed.contains(f.path)).fold(0, (a, f) => a + f.bytes);
    return UninstallReport(
      appRemoved: true,
      trashedBytes: appBytes + fileBytes,
      removed: 1 + trashed.length,
      failed: rest.length - trashed.length,
    );
  }
}

class AndroidAppManager extends AppManager {
  @override
  String get trashName => 'none';

  @override
  String get howItWorks => 'Android asks you to confirm each uninstall. Sift removes the files only after the app is gone.';

  @override
  Future<List<InstalledApp>> listApps() async {
    final raw = await AppsBridge.listApps();
    final apps = <InstalledApp>[
      for (final m in raw)
        () {
          int? n(String k) => (m[k] as num?)?.toInt();
          final appBytes = n('appBytes') ?? n('apkBytes') ?? 0;
          final data = n('dataBytes');
          final cache = n('cacheBytes') ?? 0;
          return InstalledApp(
            id: m['id'] as String,
            name: m['name'] as String,
            version: (m['version'] as String?) ?? '',
            bytes: appBytes + (data ?? 0),
            matchNames: [m['name'] as String],
            parts: {
              'app': appBytes,
              if (data != null) 'data': (data - cache).clamp(0, data),
              if (data != null) 'cache': cache,
            },
          );
        }(),
    ];
    apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return apps;
  }

  @override
  Future<Uint8List?> icon(InstalledApp app) => AppsBridge.icon(app.id);

  @override
  Future<AppFiles> findFiles(InstalledApp app) async {
    const removedWithApp = 'Android removes this with the app';
    final files = <AppFile>[
      AppFile(
        id: 'app:${app.id}',
        label: app.name,
        detail: app.version.isEmpty ? app.id : 'Version ${app.version}',
        group: AppFileGroup.app,
        bytes: app.parts['app'] ?? 0,
        locked: true,
      ),
      if (app.parts['data'] != null)
        AppFile(
          id: 'data:${app.id}',
          label: 'App data',
          detail: removedWithApp,
          group: AppFileGroup.data,
          bytes: app.parts['data']!,
          locked: true,
        ),
      if ((app.parts['cache'] ?? 0) > 0)
        AppFile(
          id: 'cache:${app.id}',
          label: 'App cache',
          detail: removedWithApp,
          group: AppFileGroup.junk,
          bytes: app.parts['cache']!,
          locked: true,
        ),
    ];
    final notes = <String>[];
    if (app.parts['data'] == null) {
      notes.add('Android only shares the size of an app\'s private data with apps that have Usage access, '
          'so the size shown is the app alone. Android still removes that data with the app.');
    }
    if (await StorageService.hasAllFilesAccess()) {
      final root = await StorageService.externalRoot() ?? '/storage/emulated/0';
      final pkg = app.id, names = app.matchNames;
      files.addAll(await Isolate.run(() => androidAppFiles(root, pkg, names)));
    } else {
      notes.add('Turn on "All files access" for Sift to also see this app\'s folders in your storage.');
    }
    return AppFiles(files, note: notes.isEmpty ? null : notes.join('\n\n'));
  }

  @override
  Future<UninstallReport> uninstall(InstalledApp app, List<AppFile> picked) async {
    var gone = await AppsBridge.uninstall(app.id);
    if (!gone) {
      // The prompt can return before the package manager has finished.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      gone = !await AppsBridge.isInstalled(app.id);
    }
    if (!gone) return const UninstallReport(appRemoved: false);
    final rest = [for (final f in picked) if (!f.locked && f.path != null) f];
    final out = await bgDelete([
      for (final f in rest) DeleteRequest(f.path!, f.bytes),
    ]);
    final locked = picked.where((f) => f.locked).fold(0, (a, f) => a + f.bytes);
    // Android may already have removed Android/media/<app> itself; that space is freed too.
    final files = out.failed == 0 ? rest.fold(0, (a, f) => a + f.bytes) : out.freed;
    return UninstallReport(
      appRemoved: true,
      freedBytes: locked + files,
      removed: 1 + out.deleted,
      failed: out.failed,
    );
  }
}

/// Preview mode on web, Windows and Linux: made-up apps, nothing is removed.
class DemoAppManager extends AppManager {
  DemoAppManager(this.as);
  final DeviceKind as;

  @override
  bool get isDemo => true;

  @override
  String get howItWorks => 'Preview mode: these apps are made up and nothing is removed.';

  static const _mac = ['Slack', 'Spotify', 'Zoom', 'Figma', 'Docker', 'Notion', 'Discord', 'VLC'];
  static const _android = ['TikTok', 'Instagram', 'Telegram', 'Spotify', 'Snapchat', 'Duolingo', 'Netflix'];

  @override
  Future<List<InstalledApp>> listApps() async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final rnd = Random(as.index);
    final names = as == DeviceKind.android ? _android : _mac;
    return [
      for (final n in names)
        InstalledApp(
          id: 'demo.${n.toLowerCase()}',
          name: n,
          version: '${1 + rnd.nextInt(9)}.${rnd.nextInt(20)}',
          bytes: pow(10, 7.5 + rnd.nextDouble() * 2).toInt(),
        ),
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<Uint8List?> icon(InstalledApp app) async => null;

  @override
  Future<AppFiles> findFiles(InstalledApp app) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final rnd = Random(app.id.hashCode);
    AppFile f(String label, AppFileGroup g, {bool locked = false, String? unsure}) => AppFile(
          id: '${app.id}:$label',
          label: label,
          detail: 'Simulated',
          group: g,
          bytes: locked ? app.bytes ?? 0 : pow(10, 5 + rnd.nextDouble() * 3).toInt(),
          locked: locked,
          unsure: unsure,
          path: '/demo/${app.id}/$label',
        );
    return AppFiles([
      f(app.name, AppFileGroup.app, locked: true),
      f('App support', AppFileGroup.data),
      f('Preferences', AppFileGroup.data),
      f('Cache', AppFileGroup.junk),
      f('Logs', AppFileGroup.junk),
      f('Cache (by name)', AppFileGroup.junk, unsure: 'Matched by name'),
    ]);
  }

  @override
  Future<UninstallReport> uninstall(InstalledApp app, List<AppFile> picked) async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    return UninstallReport(
      appRemoved: true,
      freedBytes: picked.fold(0, (a, f) => a + f.bytes),
      removed: picked.length,
    );
  }
}
