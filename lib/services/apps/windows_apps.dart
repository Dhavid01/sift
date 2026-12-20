// Windows uninstall helpers. Pure Dart (no plugins), so they're testable on any OS.
import 'dart:io';

import '../../models/installed_app.dart';
import '../scanners/fs_utils.dart';

String _sep = Platform.pathSeparator;
String _join(String a, String b) => a.endsWith(_sep) ? '$a$b' : '$a$_sep$b';
String winBaseName(String path) {
  final parts = path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
  return parts.isEmpty ? path : parts.last;
}

/// Parses `reg query <Uninstall key> /s` output into one map per sub key.
/// Each map has the registry values plus 'key' (the full key path).
List<Map<String, String>> parseRegUninstall(String output) {
  final out = <Map<String, String>>[];
  Map<String, String>? cur;
  final value = RegExp(r'^\s{2,}(.+?)\s{2,}(REG_[A-Z_]+)\s{2,}(.*)$');
  final valueEmpty = RegExp(r'^\s{2,}(.+?)\s{2,}(REG_[A-Z_]+)\s*$');
  for (final raw in output.split(RegExp(r'\r?\n'))) {
    final line = raw.trimRight();
    if (line.startsWith('HKEY_')) {
      cur = {'key': line};
      out.add(cur);
      continue;
    }
    if (cur == null) continue;
    final m = value.firstMatch(line) ?? valueEmpty.firstMatch(line);
    if (m == null) continue;
    final name = m.group(1)!.trim();
    var v = m.groupCount >= 3 ? (m.group(3) ?? '').trim() : '';
    if (m.group(2) == 'REG_DWORD' && v.startsWith('0x')) v = int.parse(v.substring(2), radix: 16).toString();
    cur[name] = v;
  }
  return out;
}

/// Only real, user-facing programs: not updates, hotfixes, or hidden components.
bool isListedProgram(Map<String, String> k) {
  final name = k['DisplayName'] ?? '';
  if (name.isEmpty) return false;
  if ((k['UninstallString'] ?? '').isEmpty && (k['QuietUninstallString'] ?? '').isEmpty) return false;
  if (k['SystemComponent'] == '1') return false;
  if ((k['ParentKeyName'] ?? '').isNotEmpty) return false;
  final release = (k['ReleaseType'] ?? '').toLowerCase();
  if (release.contains('update') || release.contains('hotfix')) return false;
  return true;
}

/// Splits an UninstallString into program and arguments.
/// MsiExec "/I{GUID}" (repair/modify) becomes "/X{GUID}" (remove).
(String, String) splitCommand(String cmd) {
  var s = cmd.trim();
  String exe, args;
  if (s.startsWith('"')) {
    final end = s.indexOf('"', 1);
    exe = end < 0 ? s.substring(1) : s.substring(1, end);
    args = end < 0 ? '' : s.substring(end + 1).trim();
  } else {
    final i = s.toLowerCase().indexOf('.exe');
    if (i < 0) {
      final sp = s.indexOf(' ');
      exe = sp < 0 ? s : s.substring(0, sp);
      args = sp < 0 ? '' : s.substring(sp + 1).trim();
    } else {
      exe = s.substring(0, i + 4);
      args = s.substring(i + 4).trim();
    }
  }
  if (winBaseName(exe).toLowerCase() == 'msiexec.exe') {
    args = args.replaceFirstMapped(RegExp(r'/I(\s*\{)', caseSensitive: false), (m) => '/X${m[1]}');
  }
  return (exe, args);
}

/// "Mozilla Firefox (x64 en-US)" and "7-Zip 23.01 (x64)" → names their folders are likely to use.
List<String> nameCandidates(String displayName, {String? installLocation}) {
  final out = <String>{};
  var n = displayName.trim();
  out.add(n);
  n = n.replaceAll(RegExp(r'\s*\([^)]*\)\s*$'), '').trim();
  out.add(n);
  n = n.replaceAll(RegExp(r'\s+v?\d+(\.\d+)+.*$'), '').trim();
  out.add(n);
  final loc = installLocation?.trim() ?? '';
  if (loc.isNotEmpty) out.add(winBaseName(loc));
  return [for (final c in out) if (c.length >= 3) c];
}

const _protectedLeafs = {
  'program files', 'program files (x86)', 'windows', 'programdata', 'users', 'appdata', 'local', 'roaming',
  'locallow', 'system32', 'syswow64', 'common files', 'desktop', 'documents', 'downloads',
};

/// Never treat a whole system folder as an app's install folder, even if the registry says so.
bool isSafeAppFolder(String path) {
  final parts = path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
  if (parts.length < 2) return false; // a bare drive like C:
  return !_protectedLeafs.contains(parts.last.toLowerCase());
}

class _Found {
  final out = <String, AppFile>{};

  void add(String path, AppFileGroup group, String label, {String? unsure}) {
    final key = path.toLowerCase();
    if (out.containsKey(key)) return;
    final FileSystemEntityType type;
    try {
      type = FileSystemEntity.typeSync(path, followLinks: false);
    } catch (_) {
      return;
    }
    if (type == FileSystemEntityType.notFound || type == FileSystemEntityType.link) return;
    final dir = type == FileSystemEntityType.directory;
    if (dir && !isSafeAppFolder(path)) return;
    var bytes = 0, files = 1;
    if (dir) {
      (bytes, files) = dirStats(path);
    } else {
      try {
        bytes = File(path).lengthSync();
      } catch (_) {}
    }
    out[key] = AppFile(
      id: path,
      path: path,
      label: label,
      group: group,
      bytes: bytes,
      files: files,
      isDirectory: dir,
      unsure: unsure,
    );
  }

  /// Children of [dir] whose name equals one of [names], ignoring case like Windows does.
  List<String> matching(String dir, Iterable<String> names, {String suffix = ''}) {
    final wanted = {for (final n in names) '${n.toLowerCase()}$suffix'};
    try {
      return [
        for (final k in Directory(dir).listSync(followLinks: false))
          if (wanted.contains(winBaseName(k.path).toLowerCase())) k.path,
      ];
    } catch (_) {
      return const [];
    }
  }
}

/// Leftovers of a Windows program in the usual places.
/// [env] needs APPDATA, LOCALAPPDATA, PROGRAMDATA, TEMP and USERPROFILE.
List<AppFile> windowsAppFiles(
  Map<String, String> env, {
  required List<String> names,
  String publisher = '',
}) {
  final f = _Found();
  final appData = env['APPDATA'] ?? '', local = env['LOCALAPPDATA'] ?? '', programData = env['PROGRAMDATA'] ?? '';
  final temp = env['TEMP'] ?? '', profile = env['USERPROFILE'] ?? '';
  const data = AppFileGroup.data, junk = AppFileGroup.junk;
  final pub = publisher.trim().replaceAll(RegExp(r'[,.]?\s*(Inc|LLC|Ltd|GmbH|Corporation|Corp|Co)\.?$'), '').trim();

  for (final (root, label, group) in [
    (appData, 'Roaming app data', data),
    (local, 'Local app data', data),
    (programData, 'Shared app data', data),
  ]) {
    if (root.isEmpty) continue;
    for (final p in f.matching(root, names)) {
      f.add(p, group, label);
    }
    // Many vendors nest: %APPDATA%\Publisher\Product
    if (pub.length >= 3) {
      for (final pubDir in f.matching(root, [pub, publisher.trim()])) {
        for (final p in f.matching(pubDir, names)) {
          f.add(p, group, label);
        }
      }
    }
  }
  if (temp.isNotEmpty) {
    for (final p in f.matching(temp, names)) {
      f.add(p, junk, 'Temporary files');
    }
  }
  final startMenu = _join(appData, 'Microsoft${_sep}Windows${_sep}Start Menu${_sep}Programs');
  for (final p in [...f.matching(startMenu, names), ...f.matching(startMenu, names, suffix: '.lnk')]) {
    f.add(p, junk, 'Start menu shortcut');
  }
  if (profile.isNotEmpty) {
    for (final p in f.matching(_join(profile, 'Desktop'), names, suffix: '.lnk')) {
      f.add(p, junk, 'Desktop shortcut');
    }
  }
  return f.out.values.toList()..sort((a, b) => b.bytes.compareTo(a.bytes));
}
