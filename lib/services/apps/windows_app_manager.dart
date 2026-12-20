import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../models/installed_app.dart';
import '../scanners/fs_utils.dart';
import '../windows_shell.dart';
import 'app_manager.dart';
import 'windows_apps.dart';

/// Programs from the registry's Uninstall lists. Each one's own uninstaller does the removal;
/// Sift then sends the leftovers you picked to the Recycle Bin.
class WindowsAppManager extends AppManager {
  static const _keys = [
    r'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
    r'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
    r'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
  ];

  final _meta = <String, Map<String, String>>{};

  @override
  String get howItWorks => 'Each app\'s own uninstaller runs first, and Windows may ask for permission. '
      'Sift moves the leftovers you pick to the Recycle Bin after the app is gone. Microsoft Store apps aren\'t listed.';

  @override
  String get trashName => 'Recycle Bin';

  @override
  bool get canReveal => true;

  Future<String> _query(String key) async {
    try {
      final r = await Process.run('reg', ['query', key, '/s']);
      return r.exitCode == 0 ? r.stdout as String : '';
    } catch (_) {
      return '';
    }
  }

  @override
  Future<List<InstalledApp>> listApps() async {
    final outs = await Future.wait([for (final k in _keys) _query(k)]);
    final seen = <String>{};
    final apps = <InstalledApp>[];
    for (final k in outs.expand(parseRegUninstall)) {
      if (!isListedProgram(k)) continue;
      final name = k['DisplayName']!;
      final version = k['DisplayVersion'] ?? '';
      // The same program often shows up under both the 64- and 32-bit keys.
      if (!seen.add('${name.toLowerCase()}|$version')) continue;
      final id = k['key']!;
      _meta[id] = k;
      final loc = (k['InstallLocation'] ?? '').replaceAll('"', '').trim();
      final kb = int.tryParse(k['EstimatedSize'] ?? '');
      apps.add(InstalledApp(
        id: id,
        name: name,
        version: version,
        path: loc.isEmpty ? null : loc,
        bytes: kb == null ? (loc.isEmpty ? 0 : null) : kb * 1024,
        matchNames: nameCandidates(name, installLocation: loc),
      ));
    }
    apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return apps;
  }

  @override
  Future<int> measure(InstalledApp app) async {
    final p = app.path;
    if (p == null || !isSafeAppFolder(p)) return app.bytes ?? 0;
    return Isolate.run(() => dirStats(p).$1);
  }

  @override
  Future<Uint8List?> icon(InstalledApp app) async {
    var icon = (_meta[app.id]?['DisplayIcon'] ?? '').trim();
    icon = icon.replaceAll('"', '').replaceFirst(RegExp(r',\s*-?\d+$'), '').trim();
    if (icon.isEmpty || !RegExp(r'\.(exe|ico)$', caseSensitive: false).hasMatch(icon)) return null;
    if (!File(icon).existsSync()) return null;
    final b64 = await WindowsShell.psText('''
Add-Type -AssemblyName System.Drawing
\$i = [System.Drawing.Icon]::ExtractAssociatedIcon(${WindowsShell.q(icon)})
\$m = New-Object System.IO.MemoryStream
\$i.ToBitmap().Save(\$m, [System.Drawing.Imaging.ImageFormat]::Png)
[Convert]::ToBase64String(\$m.ToArray())''');
    if (b64.isEmpty) return null;
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AppFiles> findFiles(InstalledApp app) async {
    final meta = _meta[app.id] ?? const {};
    final loc = app.path;
    final files = <AppFile>[
      AppFile(
        id: 'program:${app.id}',
        label: app.name,
        detail: loc == null ? 'Removed by its uninstaller' : '$loc · removed by its uninstaller',
        group: AppFileGroup.app,
        bytes: app.bytes ?? await measure(app),
        path: loc,
        locked: true,
      ),
    ];
    final env = Map<String, String>.from(Platform.environment);
    final names = app.matchNames, publisher = meta['Publisher'] ?? '';
    final found = await Isolate.run(() => windowsAppFiles(env, names: names, publisher: publisher));
    files.addAll(found.where((f) => loc == null || f.path!.toLowerCase() != loc.toLowerCase()));
    return AppFiles(files);
  }

  String _processFilter(String loc) =>
      "Get-Process | Where-Object { \$_.Path -and \$_.Path.StartsWith(${WindowsShell.q(loc)}, 'OrdinalIgnoreCase') }";

  @override
  Future<bool> isRunning(InstalledApp app) async {
    final loc = app.path;
    if (loc == null || !isSafeAppFolder(loc)) return false;
    final n = await WindowsShell.psText('@(${_processFilter(loc)}).Count');
    return (int.tryParse(n) ?? 0) > 0;
  }

  @override
  Future<void> quit(InstalledApp app) async {
    final loc = app.path;
    if (loc == null || !isSafeAppFolder(loc)) return;
    await WindowsShell.psText('${_processFilter(loc)} | ForEach-Object { [void]\$_.CloseMainWindow() }');
    for (var i = 0; i < 20 && await isRunning(app); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<bool> _stillInstalled(String key) async {
    try {
      return (await Process.run('reg', ['query', key])).exitCode == 0;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<UninstallReport> uninstall(InstalledApp app, List<AppFile> picked) async {
    final meta = _meta[app.id] ?? const {};
    final cmd = (meta['UninstallString'] ?? meta['QuietUninstallString'] ?? '').trim();
    if (cmd.isEmpty) {
      return UninstallReport(appRemoved: false, problem: '${app.name} has no uninstaller registered with Windows.');
    }
    final (exe, args) = splitCommand(cmd);
    // RunAs shows the Windows permission prompt; -Wait blocks until the uninstaller exits.
    final argPart = args.isEmpty ? '' : ' -ArgumentList ${WindowsShell.q(args)}';
    try {
      await WindowsShell.ps('Start-Process -FilePath ${WindowsShell.q(exe)}$argPart -Verb RunAs -Wait');
    } catch (_) {}

    // Some uninstallers hand off to a copy of themselves and return at once, so keep checking for 3 minutes.
    var gone = !await _stillInstalled(app.id);
    for (var i = 0; !gone && i < 90; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      gone = !await _stillInstalled(app.id);
    }
    if (!gone) {
      return UninstallReport(
        appRemoved: false,
        problem: '${app.name} is still installed. If you cancelled its uninstaller or the Windows permission prompt, '
            'nothing was removed. Otherwise try again, or remove it from Settings › Apps.',
      );
    }

    final appBytes = picked.where((f) => f.locked).fold(0, (a, f) => a + f.bytes);
    final rest = [
      for (final f in picked)
        if (!f.locked && f.path != null) f,
      // Uninstallers often leave the install folder behind with a few files in it.
      if (app.path != null && isSafeAppFolder(app.path!) && Directory(app.path!).existsSync())
        AppFile(id: app.path!, path: app.path, label: 'Install folder', group: AppFileGroup.app, bytes: 0),
    ];
    final recycled = await WindowsShell.recycle([for (final f in rest) f.path!]);
    bool went(AppFile f) => recycled.any((p) => p.toLowerCase() == f.path!.toLowerCase());
    return UninstallReport(
      appRemoved: true,
      freedBytes: appBytes,
      trashedBytes: rest.where(went).fold(0, (a, f) => a + f.bytes),
      removed: 1 + rest.where(went).length,
      failed: rest.where((f) => !went(f)).length,
    );
  }
}
