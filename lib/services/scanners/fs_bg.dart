// Background-isolate wrappers. Each closure captures only plain arguments.
import 'dart:isolate';

import 'fs_utils.dart';

Future<List<FsEntry>> bgChildren(String root,
        {int minBytes = 0, Set<String> exclude = const {}, Set<String> excludePrefixes = const {}, int? olderThanMs}) =>
    Isolate.run(() => childrenWithSizes(root,
        minBytes: minBytes, excludeNames: exclude, excludePrefixes: excludePrefixes, olderThanMs: olderThanMs));

Future<FsEntry?> bgMeasure(String path) => Isolate.run(() => measureDir(path));

Future<bool> bgCanList(String path) => Isolate.run(() => canList(path));

Future<List<FsEntry>> bgFindExt(List<String> roots, Set<String> exts,
        {int maxDepth = 5, int minBytes = 0, Set<String> skipPaths = const {}}) =>
    Isolate.run(() => findByExtensions(roots, exts, maxDepth: maxDepth, minBytes: minBytes, skipPaths: skipPaths));

Future<List<FsEntry>> bgLargeOld(List<String> roots,
        {required int minBytes, required int olderThanMs, int maxDepth = 5, Set<String> skipPaths = const {}}) =>
    Isolate.run(() => findLargeOld(roots,
        minBytes: minBytes, olderThanMs: olderThanMs, maxDepth: maxDepth, skipPaths: skipPaths));

Future<List<FsEntry>> bgEmptyDirs(List<String> roots,
        {int maxDepth = 5, Set<String> protectedPaths = const {}, Set<String> skipPaths = const {}}) =>
    Isolate.run(() => findEmptyDirs(roots, maxDepth: maxDepth, protectedPaths: protectedPaths, skipPaths: skipPaths));

Future<List<DupEntry>> bgDuplicates(List<String> roots,
        {int minBytes = 512 * 1024, int maxDepth = 5, Set<String> skipPaths = const {}}) =>
    Isolate.run(() => findDuplicates(roots, minBytes: minBytes, maxDepth: maxDepth, skipPaths: skipPaths));

Future<DeleteOutcome> bgDelete(List<DeleteRequest> reqs) => Isolate.run(() => deletePaths(reqs));

Future<List<FsEntry>> bgNamedDirs(String root, Set<String> names, {int maxDepth = 6, int minBytes = 1}) =>
    Isolate.run(() => findNamedDirs(root, names, maxDepth: maxDepth, minBytes: minBytes));

int daysAgoMs(int days) => DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
