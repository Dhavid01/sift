// Finds the files an app keeps outside its bundle. Pure dart:io, so it runs
// in a background isolate and is easy to test.
import 'dart:io';

import '../../models/installed_app.dart';
import '../scanners/fs_utils.dart';

class _Collector {
  final out = <String, AppFile>{};

  void add(String path, AppFileGroup group, String label, {String? unsure}) {
    if (out.containsKey(path)) return;
    final FileSystemEntityType type;
    try {
      type = FileSystemEntity.typeSync(path, followLinks: false);
    } catch (_) {
      return;
    }
    if (type == FileSystemEntityType.notFound || type == FileSystemEntityType.link) return;
    final dir = type == FileSystemEntityType.directory;
    var bytes = 0, files = 1;
    if (dir) {
      (bytes, files) = dirStats(path);
    } else {
      try {
        bytes = File(path).lengthSync();
      } catch (_) {}
    }
    out[path] = AppFile(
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

  List<String> children(String dir) {
    try {
      return [for (final k in Directory(dir).listSync(followLinks: false)) k.path.split('/').last];
    } catch (_) {
      return const [];
    }
  }

  List<AppFile> sorted() => out.values.toList()..sort((a, b) => b.bytes.compareTo(a.bytes));
}

const _suffixes = ['.plist', '.savedState', '.binarycookies'];

String _stripSuffix(String n) {
  for (final s in _suffixes) {
    if (n.endsWith(s)) return n.substring(0, n.length - s.length);
  }
  return n;
}

/// Everything in ~/Library that belongs to the Mac app [id].
/// [names] are folder names the app may use (its Finder name, CFBundleName).
/// [otherIds] are the other installed apps, so "com.google.Chrome.canary"
/// is never mistaken for part of "com.google.Chrome".
List<AppFile> macAppFiles(String home, String id, List<String> names, Set<String> otherIds) {
  final lib = '$home/Library';
  final c = _Collector();
  const data = AppFileGroup.data, junk = AppFileGroup.junk;

  bool ownedByOther(String candidate) => otherIds.any(
      (o) => o != id && o.length > id.length && o.startsWith(id) && (candidate == o || candidate.startsWith('$o.')));

  /// Exact matches are certain; "id.something" is very likely the same app (a helper, an updater).
  void scan(String dir, AppFileGroup g, String label) {
    for (final n in c.children(dir)) {
      final base = _stripSuffix(n);
      if (base == id) {
        c.add('$dir/$n', g, label);
      } else if (base.startsWith('$id.') && !ownedByOther(base)) {
        c.add('$dir/$n', g, label, unsure: 'Related id: $base');
      }
    }
  }

  // Settings & data
  c.add('$lib/Application Support/$id', data, 'App support');
  c.add('$lib/Containers/$id', data, 'App container');
  c.add('$lib/Application Scripts/$id', data, 'App scripts');
  scan('$lib/Preferences', data, 'Preferences');
  for (final n in c.children('$lib/Preferences/ByHost')) {
    if (n.startsWith('$id.') && n.endsWith('.plist')) c.add('$lib/Preferences/ByHost/$n', data, 'Preferences');
  }
  for (final n in c.children('$lib/Group Containers')) {
    if (n == id || n.endsWith('.$id')) c.add('$lib/Group Containers/$n', data, 'Shared container');
  }
  scan('$lib/LaunchAgents', data, 'Starts at login');

  // Caches & temporary files
  scan('$lib/Caches', junk, 'Cache');
  scan('$lib/Logs', junk, 'Logs');
  c.add('$lib/Saved Application State/$id.savedState', junk, 'Saved window state');
  scan('$lib/HTTPStorages', junk, 'Web storage');
  c.add('$lib/WebKit/$id', junk, 'Web cache');
  c.add('$lib/Cookies/$id.binarycookies', junk, 'Cookies');

  // Many apps (Electron ones especially) name their folders after the app, not the id.
  for (final n in {...names}) {
    if (n.trim().length < 4 || n.contains('/')) continue;
    const why = 'Matched by name';
    c.add('$lib/Application Support/$n', data, 'App support', unsure: why);
    c.add('$lib/Caches/$n', junk, 'Cache', unsure: why);
    c.add('$lib/Logs/$n', junk, 'Logs', unsure: why);
  }
  return c.sorted();
}

/// Shared-storage folders that belong to the Android app [pkg].
List<AppFile> androidAppFiles(String root, String pkg, List<String> names) {
  final c = _Collector();
  c.add('$root/Android/media/$pkg', AppFileGroup.data, 'Media folder');
  // Android 11+ hides these two from other apps; on older phones Sift can see them.
  c.add('$root/Android/data/$pkg', AppFileGroup.data, 'App files');
  c.add('$root/Android/obb/$pkg', AppFileGroup.data, 'Downloaded game data');

  const keep = {
    'android', 'download', 'downloads', 'documents', 'dcim', 'pictures', 'music', 'movies', 'alarms',
    'notifications', 'ringtones', 'podcasts', 'audiobooks', 'recordings',
  };
  final wanted = {for (final n in names) if (n.trim().length >= 4) n.trim().toLowerCase()};
  for (final n in c.children(root)) {
    final lower = n.toLowerCase();
    if (keep.contains(lower) || !wanted.contains(lower)) continue;
    c.add('$root/$n', AppFileGroup.data, 'Folder named after the app', unsure: 'Matched by name');
  }
  return c.sorted();
}
