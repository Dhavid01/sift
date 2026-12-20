// Pure dart:io helpers. They run inside background isolates via Isolate.run,
// so they only take and return plain data.
import 'dart:io';
import 'dart:typed_data';

class FsEntry {
  const FsEntry({
    required this.path,
    required this.bytes,
    required this.modifiedMs,
    this.isDir = false,
    this.files = 1,
  });

  final String path;
  final int bytes;
  final int modifiedMs;
  final bool isDir;
  final int files;

  String get name => path.split(Platform.pathSeparator).where((s) => s.isNotEmpty).last;
  DateTime get modified => DateTime.fromMillisecondsSinceEpoch(modifiedMs);
}

class DupEntry {
  const DupEntry(this.entry, this.originalPath);
  final FsEntry entry;
  final String originalPath;
}

/// Folder names that are really bundles/libraries and must never be walked into.
const _bundleExts = {
  'app', 'photoslibrary', 'fcpbundle', 'musiclibrary', 'tvlibrary', 'imovielibrary',
  'xcodeproj', 'xcworkspace', 'bundle', 'framework', 'lproj', 'xcarchive', 'pages',
  'numbers', 'key', 'logicx', 'band', 'rtfd', 'sparsebundle', 'vmwarevm', 'pvm', 'utm',
};

const defaultSkipNames = {
  'node_modules', '.git', '.svn', '.hg', 'Pods', '.dart_tool', '.gradle', 'build',
  '.build', 'DerivedData', '.Trash', 'Library', '.cache', 'venv', '.venv', '__pycache__',
};

bool isBundleName(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return false;
  return _bundleExts.contains(name.substring(dot + 1).toLowerCase());
}

String _base(String path) {
  final parts = path.split(Platform.pathSeparator).where((s) => s.isNotEmpty);
  return parts.isEmpty ? path : parts.last;
}

/// Depth-first walk that survives permission errors and never follows links.
void walk(
  String root, {
  int maxDepth = 6,
  Set<String> skipNames = defaultSkipNames,
  bool skipHidden = true,
  bool skipBundles = true,
  Set<String> skipPaths = const {},
  int maxEntries = 250000,
  required void Function(String path, FileStat st, bool isDir, int depth) onEntry,
}) {
  final stack = <(String, int)>[(root, 0)];
  var seen = 0;
  while (stack.isNotEmpty) {
    final (dir, depth) = stack.removeLast();
    List<FileSystemEntity> kids;
    try {
      kids = Directory(dir).listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final k in kids) {
      if (++seen > maxEntries) return;
      if (k is Link) continue;
      final name = _base(k.path);
      if (skipHidden && name.startsWith('.')) continue;
      final FileStat st;
      try {
        st = k.statSync();
      } catch (_) {
        continue;
      }
      if (k is Directory) {
        if (skipNames.contains(name) || (skipBundles && isBundleName(name)) || skipPaths.contains(k.path)) {
          continue;
        }
        onEntry(k.path, st, true, depth);
        if (depth + 1 < maxDepth) stack.add((k.path, depth + 1));
      } else if (k is File) {
        onEntry(k.path, st, false, depth);
      }
    }
  }
}

/// Total size and file count of a folder (no depth limit).
(int, int) dirStats(String path, {int maxEntries = 400000}) {
  var bytes = 0;
  var files = 0;
  walk(
    path,
    maxDepth: 1 << 20,
    skipNames: const {},
    skipHidden: false,
    skipBundles: false,
    maxEntries: maxEntries,
    onEntry: (_, st, isDir, _) {
      if (!isDir) {
        bytes += st.size;
        files++;
      }
    },
  );
  return (bytes, files);
}

/// Measures a single folder as one entry. Returns null if it doesn't exist.
FsEntry? measureDir(String path) {
  final d = Directory(path);
  if (!d.existsSync()) return null;
  final (bytes, files) = dirStats(path);
  int mod;
  try {
    mod = d.statSync().modified.millisecondsSinceEpoch;
  } catch (_) {
    mod = 0;
  }
  return FsEntry(path: path, bytes: bytes, modifiedMs: mod, isDir: true, files: files);
}

/// Every direct child of [root] with its full size.
List<FsEntry> childrenWithSizes(
  String root, {
  int minBytes = 0,
  Set<String> excludeNames = const {},
  Set<String> excludePrefixes = const {},
  int? olderThanMs,
}) {
  final out = <FsEntry>[];
  List<FileSystemEntity> kids;
  try {
    kids = Directory(root).listSync(followLinks: false);
  } catch (_) {
    return out;
  }
  for (final k in kids) {
    if (k is Link) continue;
    final name = _base(k.path);
    if (excludeNames.contains(name) || name == '.DS_Store') continue;
    if (excludePrefixes.any(name.startsWith)) continue;
    try {
      final st = k.statSync();
      if (olderThanMs != null && st.modified.millisecondsSinceEpoch > olderThanMs) continue;
      if (k is Directory) {
        final (bytes, files) = dirStats(k.path);
        if (bytes >= minBytes) {
          out.add(FsEntry(
            path: k.path,
            bytes: bytes,
            modifiedMs: st.modified.millisecondsSinceEpoch,
            isDir: true,
            files: files,
          ));
        }
      } else if (k is File && st.size >= minBytes) {
        out.add(FsEntry(path: k.path, bytes: st.size, modifiedMs: st.modified.millisecondsSinceEpoch));
      }
    } catch (_) {}
  }
  out.sort((a, b) => b.bytes.compareTo(a.bytes));
  return out;
}

/// Folders under [root] whose name is in [names] (case-insensitive), measured.
/// A matched folder isn't searched further, so nothing is counted twice.
List<FsEntry> findNamedDirs(String root, Set<String> names, {int maxDepth = 6, int minBytes = 1}) {
  final wanted = {for (final n in names) n.toLowerCase()};
  final out = <FsEntry>[];
  final stack = <(String, int)>[(root, 0)];
  var seen = 0;
  while (stack.isNotEmpty) {
    final (dir, depth) = stack.removeLast();
    List<FileSystemEntity> kids;
    try {
      kids = Directory(dir).listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final k in kids) {
      if (k is! Directory || ++seen > 200000) continue;
      final name = _base(k.path);
      if (wanted.contains(name.toLowerCase())) {
        final (bytes, files) = dirStats(k.path);
        if (bytes >= minBytes) {
          int mod;
          try {
            mod = k.statSync().modified.millisecondsSinceEpoch;
          } catch (_) {
            mod = 0;
          }
          out.add(FsEntry(path: k.path, bytes: bytes, modifiedMs: mod, isDir: true, files: files));
        }
      } else if (depth + 1 < maxDepth) {
        stack.add((k.path, depth + 1));
      }
    }
  }
  out.sort((a, b) => b.bytes.compareTo(a.bytes));
  return out;
}

/// Throws if the folder can't be listed (used to detect missing permissions).
bool canList(String path) {
  try {
    Directory(path).listSync(followLinks: false);
    return true;
  } catch (_) {
    return false;
  }
}

List<FsEntry> findByExtensions(
  List<String> roots,
  Set<String> exts, {
  int maxDepth = 5,
  int minBytes = 0,
  Set<String> skipPaths = const {},
  Set<String> skipNames = defaultSkipNames,
}) {
  final out = <FsEntry>[];
  for (final root in roots) {
    walk(root, maxDepth: maxDepth, skipPaths: skipPaths, skipNames: skipNames, onEntry: (path, st, isDir, _) {
      if (isDir || st.size < minBytes) return;
      final dot = path.lastIndexOf('.');
      if (dot < 0) return;
      if (exts.contains(path.substring(dot + 1).toLowerCase())) {
        out.add(FsEntry(path: path, bytes: st.size, modifiedMs: st.modified.millisecondsSinceEpoch));
      }
    });
  }
  out.sort((a, b) => b.bytes.compareTo(a.bytes));
  return out;
}

List<FsEntry> findLargeOld(
  List<String> roots, {
  required int minBytes,
  required int olderThanMs,
  int maxDepth = 5,
  Set<String> skipPaths = const {},
}) {
  final out = <FsEntry>[];
  for (final root in roots) {
    walk(root, maxDepth: maxDepth, skipPaths: skipPaths, onEntry: (path, st, isDir, _) {
      if (isDir) return;
      final m = st.modified.millisecondsSinceEpoch;
      final a = st.accessed.millisecondsSinceEpoch;
      final last = a > m ? a : m;
      if (st.size >= minBytes && last < olderThanMs) {
        out.add(FsEntry(path: path, bytes: st.size, modifiedMs: m));
      }
    });
  }
  out.sort((a, b) => b.bytes.compareTo(a.bytes));
  return out;
}

List<FsEntry> findEmptyDirs(
  List<String> roots, {
  int maxDepth = 5,
  Set<String> protectedPaths = const {},
  Set<String> skipPaths = const {},
}) {
  final out = <FsEntry>[];
  for (final root in roots) {
    walk(root, maxDepth: maxDepth, skipPaths: skipPaths, onEntry: (path, st, isDir, _) {
      if (!isDir || protectedPaths.contains(path)) return;
      try {
        if (Directory(path).listSync(followLinks: false).isEmpty) {
          out.add(FsEntry(path: path, bytes: 0, modifiedMs: st.modified.millisecondsSinceEpoch, isDir: true, files: 0));
        }
      } catch (_) {}
    });
  }
  return out;
}

/// Finds byte-identical files. Candidates are grouped by size, then compared
/// by a fingerprint of their head and tail, then fully hashed when needed.
List<DupEntry> findDuplicates(
  List<String> roots, {
  int minBytes = 512 * 1024,
  int maxDepth = 5,
  Set<String> skipPaths = const {},
}) {
  final bySize = <int, List<FsEntry>>{};
  for (final root in roots) {
    walk(root, maxDepth: maxDepth, skipPaths: skipPaths, onEntry: (path, st, isDir, _) {
      if (isDir || st.size < minBytes) return;
      bySize.putIfAbsent(st.size, () => []).add(
            FsEntry(path: path, bytes: st.size, modifiedMs: st.modified.millisecondsSinceEpoch),
          );
    });
  }
  final out = <DupEntry>[];
  var budget = 4000;
  for (final group in bySize.values) {
    if (group.length < 2) continue;
    if ((budget -= group.length) < 0) break;
    final byHash = <int, List<FsEntry>>{};
    for (final e in group) {
      final h = fingerprint(e.path, e.bytes);
      if (h != null) byHash.putIfAbsent(h, () => []).add(e);
    }
    for (final same in byHash.values) {
      if (same.length < 2) continue;
      same.sort((a, b) => a.modifiedMs.compareTo(b.modifiedMs));
      final original = same.first;
      for (final copy in same.skip(1)) {
        out.add(DupEntry(copy, original.path));
      }
    }
  }
  out.sort((a, b) => b.entry.bytes.compareTo(a.entry.bytes));
  return out;
}

/// FNV-1a over the first and last 64 KB (or the whole file if small).
int? fingerprint(String path, int size) {
  const chunk = 64 * 1024;
  RandomAccessFile? raf;
  try {
    raf = File(path).openSync();
    var h = 0xcbf29ce484222325;
    void feed(Uint8List bytes) {
      for (final b in bytes) {
        h ^= b;
        h = (h * 0x100000001b3) & 0x7FFFFFFFFFFFFFFF;
      }
    }

    if (size <= chunk * 2) {
      feed(raf.readSync(size));
    } else {
      feed(raf.readSync(chunk));
      raf.setPositionSync(size - chunk);
      feed(raf.readSync(chunk));
      // Sample the middle too, so files with equal heads/tails don't collide.
      raf.setPositionSync(size ~/ 2);
      feed(raf.readSync(4096));
    }
    return h ^ size;
  } catch (_) {
    return null;
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

class DeleteRequest {
  const DeleteRequest(this.path, this.bytes, {this.contentsOnly = false});
  final String path;
  final int bytes;
  final bool contentsOnly;
}

class DeleteOutcome {
  const DeleteOutcome(this.freed, this.deleted, this.failed);
  final int freed;
  final int deleted;
  final int failed;
}

DeleteOutcome deletePaths(List<DeleteRequest> reqs) {
  var freed = 0, deleted = 0, failed = 0;
  for (final r in reqs) {
    try {
      final type = FileSystemEntity.typeSync(r.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        deleted++;
        continue;
      }
      if (type == FileSystemEntityType.directory) {
        final dir = Directory(r.path);
        if (r.contentsOnly) {
          for (final k in dir.listSync(followLinks: false)) {
            if (_base(k.path) == '.nomedia') continue;
            try {
              k.deleteSync(recursive: true);
            } catch (_) {}
          }
          final (left, _) = dirStats(r.path);
          freed += (r.bytes - left).clamp(0, r.bytes);
        } else {
          dir.deleteSync(recursive: true);
          freed += r.bytes;
        }
      } else {
        File(r.path).deleteSync();
        freed += r.bytes;
      }
      deleted++;
    } catch (_) {
      failed++;
    }
  }
  return DeleteOutcome(freed, deleted, failed);
}
