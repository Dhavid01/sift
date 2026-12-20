import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sift/models/installed_app.dart';
import 'package:sift/services/apps/app_files.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('sift_apps'));
  tearDown(() => tmp.deleteSync(recursive: true));

  void put(String rel, [int size = 10]) =>
      File('${tmp.path}/$rel')..createSync(recursive: true)..writeAsBytesSync(List.filled(size, 0));

  String rel(AppFile f) => f.path!.substring(tmp.path.length + 1);

  test('finds a Mac app\'s files by id, and flags name and related-id matches', () {
    const id = 'com.tinyspeck.slackmacgap';
    put('Library/Application Support/$id/db', 100);
    put('Library/Preferences/$id.plist');
    put('Library/Caches/$id/blob', 50);
    put('Library/Caches/$id.ShipIt/update.zip', 30);
    put('Library/Saved Application State/$id.savedState/data');
    put('Library/Application Support/Slack/storage', 70);
    put('Library/Group Containers/ABCDE12345.$id/x');
    // Not Slack's:
    put('Library/Caches/com.other.app/x');
    put('Library/Preferences/com.tinyspeck.slackmacgapbeta.plist');

    final found = macAppFiles(tmp.path, id, ['Slack'], {id});
    final byPath = {for (final f in found) rel(f): f};

    expect(byPath.keys, containsAll([
      'Library/Application Support/$id',
      'Library/Preferences/$id.plist',
      'Library/Caches/$id',
      'Library/Caches/$id.ShipIt',
      'Library/Saved Application State/$id.savedState',
      'Library/Application Support/Slack',
      'Library/Group Containers/ABCDE12345.$id',
    ]));
    expect(byPath.keys.where((p) => p.contains('com.other.app') || p.contains('slackmacgapbeta')), isEmpty);
    expect(byPath['Library/Caches/$id']!.group, AppFileGroup.junk);
    expect(byPath['Library/Application Support/$id']!.group, AppFileGroup.data);
    expect(byPath['Library/Application Support/$id']!.startsPicked, isTrue);
    expect(byPath['Library/Application Support/Slack']!.unsure, 'Matched by name');
    expect(byPath['Library/Caches/$id.ShipIt']!.unsure, startsWith('Related id'));
    expect(byPath['Library/Application Support/$id']!.bytes, 100);
  });

  test('never claims another installed app that shares the id prefix', () {
    put('Library/Caches/com.google.Chrome/a');
    put('Library/Caches/com.google.Chrome.canary/b');
    final found = macAppFiles(tmp.path, 'com.google.Chrome', ['Google Chrome'],
        {'com.google.Chrome', 'com.google.Chrome.canary'});
    expect(found.map(rel), ['Library/Caches/com.google.Chrome']);
  });

  test('Android: app folders in shared storage, plus a same-name folder marked unsure', () {
    put('Android/media/org.telegram.messenger/Telegram/x.jpg', 40);
    put('Telegram/Telegram Images/y.jpg', 20);
    put('Download/telegram.txt');
    final found = androidAppFiles(tmp.path, 'org.telegram.messenger', ['Telegram']);
    final byPath = {for (final f in found) rel(f): f};
    expect(byPath.keys, unorderedEquals(['Android/media/org.telegram.messenger', 'Telegram']));
    expect(byPath['Telegram']!.unsure, 'Matched by name');
    expect(byPath['Android/media/org.telegram.messenger']!.startsPicked, isTrue);
  });
}
