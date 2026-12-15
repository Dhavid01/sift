import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sift/services/scanners/chat_apps.dart';
import 'package:sift/services/scanners/fs_utils.dart';
import 'package:sift/services/scanners/mac_scanner.dart';
import 'package:sift/utils/format.dart';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('sift_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  File put(String rel, List<int> bytes, {DateTime? modified}) {
    final f = File('${tmp.path}/$rel')..createSync(recursive: true);
    f.writeAsBytesSync(bytes);
    if (modified != null) f.setLastModifiedSync(modified);
    return f;
  }

  test('formatBytes uses decimal units', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(1500), '1.50 KB');
    expect(formatBytes(12_300_000), '12.3 MB');
    expect(formatBytes(256_000_000_000), '256 GB');
    expect(formatCount(1234567), '1,234,567');
  });

  test('dirStats sums nested files', () {
    put('a/1.bin', List.filled(100, 1));
    put('a/b/2.bin', List.filled(50, 1));
    final (bytes, files) = dirStats('${tmp.path}/a');
    expect(bytes, 150);
    expect(files, 2);
  });

  test('findDuplicates keeps the oldest copy', () {
    final data = List.generate(600 * 1024, (i) => i % 251);
    put('orig.bin', data, modified: DateTime(2020));
    put('sub/copy.bin', data, modified: DateTime(2024));
    put('different.bin', List.generate(600 * 1024, (i) => i % 13));
    final dups = findDuplicates([tmp.path], minBytes: 1024);
    expect(dups, hasLength(1));
    expect(dups.single.entry.path, endsWith('copy.bin'));
    expect(dups.single.originalPath, endsWith('orig.bin'));
  });

  test('findByExtensions and empty dirs', () {
    put('Download/app.apk', [1, 2, 3]);
    put('Download/notes.txt', [1]);
    Directory('${tmp.path}/Empty/Inner').createSync(recursive: true);
    expect(findByExtensions([tmp.path], {'apk'}).map((e) => e.name), ['app.apk']);
    expect(findEmptyDirs([tmp.path]).map((e) => e.name), ['Inner']);
  });

  test('deletePaths can empty a folder but keep it', () {
    put('cache/x.bin', List.filled(10, 0));
    put('cache/y/z.bin', List.filled(20, 0));
    final out = deletePaths([DeleteRequest('${tmp.path}/cache', 30, contentsOnly: true)]);
    expect(out.freed, 30);
    expect(Directory('${tmp.path}/cache').existsSync(), isTrue);
    expect(Directory('${tmp.path}/cache').listSync(), isEmpty);
  });

  test('emptying a folder keeps .nomedia', () {
    put('.Links/.nomedia', [1]);
    put('.Links/abc', List.filled(40, 0));
    deletePaths([DeleteRequest('${tmp.path}/.Links', 41, contentsOnly: true)]);
    expect(Directory('${tmp.path}/.Links').listSync().map((e) => e.path.split('/').last), ['.nomedia']);
  });

  test('WhatsApp statuses: expired ones are picked, live ones are not', () {
    final now = DateTime(2026, 12, 15, 12);
    FsEntry at(String name, Duration age) =>
        FsEntry(path: '/s/$name', bytes: 100, modifiedMs: now.subtract(age).millisecondsSinceEpoch);
    final old = ChatApps.statusItem(at('a.mp4', const Duration(hours: 30)), 'WhatsApp', now);
    final live = ChatApps.statusItem(at('b.jpg', const Duration(hours: 19)), 'WhatsApp', now);
    expect(old.preselect, isTrue);
    expect(old.title, 'WhatsApp · Video status');
    expect(old.detail, startsWith('Expired'));
    expect(live.preselect, isFalse);
    expect(live.title, 'WhatsApp · Photo status');
    expect(live.detail, 'Live · 5h left');
    expect(([live, old]..sort(ChatApps.compareStatuses)).first, same(old));
  });

  test('childrenWithSizes can skip names by prefix', () {
    put('com.apple.quicklook/x', [1]);
    put('flutter_tools.abc/y', [1, 2]);
    final names = childrenWithSizes(tmp.path, excludePrefixes: {'com.apple.'}).map((e) => e.name);
    expect(names, ['flutter_tools.abc']);
  });

  test('gradleDaemonRunning answers without throwing', () async {
    expect(await MacScanner.gradleDaemonRunning(), isA<bool>());
  });

  test('prettyName turns bundle ids into app names', () {
    expect(MacScanner.prettyName('com.spotify.client'), 'Spotify');
    expect(MacScanner.prettyName('com.google.Chrome'), 'Chrome');
    expect(MacScanner.prettyName('Homebrew'), 'Homebrew');
  });
}
