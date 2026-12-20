import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sift/models/installed_app.dart';
import 'package:sift/services/apps/windows_apps.dart';

const _reg = r'''

HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip
    DisplayName    REG_SZ    7-Zip 23.01 (x64)
    DisplayVersion    REG_SZ    23.01
    Publisher    REG_SZ    Igor Pavlov
    InstallLocation    REG_SZ    C:\Program Files\7-Zip\
    UninstallString    REG_SZ    "C:\Program Files\7-Zip\Uninstall.exe"
    EstimatedSize    REG_DWORD    0x1694

HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{90160000-008C-0000-1000-0000000FF1CE}
    DisplayName    REG_SZ    Office 16 Click-to-Run Extensibility Component
    SystemComponent    REG_DWORD    0x1
    UninstallString    REG_SZ    MsiExec.exe /X{90160000-008C-0000-1000-0000000FF1CE}

HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{AC76BA86-7AD7-1033-7B44-AC0F074E4100}
    DisplayName    REG_SZ    Adobe Acrobat Reader
    UninstallString    REG_SZ    MsiExec.exe /I{AC76BA86-7AD7-1033-7B44-AC0F074E4100}
    InstallLocation    REG_SZ    

HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\KB5034441
    DisplayName    REG_SZ    Security Update for Windows (KB5034441)
    ParentKeyName    REG_SZ    OperatingSystem
    UninstallString    REG_SZ    foo.exe
''';

void main() {
  test('parses reg query output and keeps only real programs', () {
    final keys = parseRegUninstall(_reg);
    expect(keys, hasLength(4));
    expect(keys.first['DisplayName'], '7-Zip 23.01 (x64)');
    expect(keys.first['EstimatedSize'], '5780');
    expect(keys.first['key'], endsWith(r'\Uninstall\7-Zip'));
    expect(keys[2]['InstallLocation'], '');
    expect(keys.where(isListedProgram).map((k) => k['DisplayName']), ['7-Zip 23.01 (x64)', 'Adobe Acrobat Reader']);
  });

  test('splits uninstall commands and turns MSI repair into remove', () {
    expect(splitCommand(r'"C:\Program Files\7-Zip\Uninstall.exe"'), (r'C:\Program Files\7-Zip\Uninstall.exe', ''));
    expect(splitCommand(r'"C:\App\unins000.exe" /SILENT'), (r'C:\App\unins000.exe', '/SILENT'));
    expect(splitCommand('MsiExec.exe /I{AC76BA86-7AD7}'), ('MsiExec.exe', '/X{AC76BA86-7AD7}'));
    expect(splitCommand(r'C:\Program Files\Foo Bar\uninst.exe --remove'), (r'C:\Program Files\Foo Bar\uninst.exe', '--remove'));
  });

  test('name candidates drop versions and architecture', () {
    expect(nameCandidates('7-Zip 23.01 (x64)', installLocation: r'C:\Program Files\7-Zip\'),
        containsAll(['7-Zip 23.01 (x64)', '7-Zip 23.01', '7-Zip']));
    expect(nameCandidates('Mozilla Firefox (x64 en-US)'), contains('Mozilla Firefox'));
  });

  test('never treats a system folder as an app folder', () {
    expect(isSafeAppFolder(r'C:\Program Files'), isFalse);
    expect(isSafeAppFolder(r'C:\Program Files (x86)\'), isFalse);
    expect(isSafeAppFolder(r'C:\'), isFalse);
    expect(isSafeAppFolder(r'C:\Users\me\AppData\Local'), isFalse);
    expect(isSafeAppFolder(r'C:\Program Files\7-Zip'), isTrue);
  });

  test('finds leftovers in AppData, ProgramData, Temp and Start menu', () {
    final tmp = Directory.systemTemp.createTempSync('sift_win');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final s = Platform.pathSeparator;
    String d(String rel) => '${tmp.path}$s${rel.replaceAll('/', s)}';
    void put(String rel, [int n = 10]) => File(d(rel))..createSync(recursive: true)..writeAsBytesSync(List.filled(n, 0));
    put('Roaming/Notepad++/config.xml', 100);
    put('Local/Notepad++/session.xml', 40);
    put('Local/Don Ho/Notepad++/x', 5);
    put('Local/Other App/x');
    put('ProgramData/notepad++/plugins.xml', 20);
    put('Temp/Notepad++/crash.dmp', 60);
    put('Roaming/Microsoft/Windows/Start Menu/Programs/Notepad++.lnk', 1);
    put('Profile/Desktop/Notepad++.lnk', 1);
    final env = {
      'APPDATA': d('Roaming'),
      'LOCALAPPDATA': d('Local'),
      'PROGRAMDATA': d('ProgramData'),
      'TEMP': d('Temp'),
      'USERPROFILE': d('Profile'),
    };
    final found = windowsAppFiles(env, names: ['Notepad++'], publisher: 'Don Ho');
    final rels = {for (final f in found) f.path!.substring(tmp.path.length + 1).replaceAll(s, '/'): f};
    expect(rels.keys, unorderedEquals([
      'Roaming/Notepad++',
      'Local/Notepad++',
      'Local/Don Ho/Notepad++',
      'ProgramData/notepad++',
      'Temp/Notepad++',
      'Roaming/Microsoft/Windows/Start Menu/Programs/Notepad++.lnk',
      'Profile/Desktop/Notepad++.lnk',
    ]));
    expect(rels['Temp/Notepad++']!.group, AppFileGroup.junk);
    expect(rels['Roaming/Notepad++']!.group, AppFileGroup.data);
    expect(rels['Roaming/Notepad++']!.bytes, 100);
  });
}
