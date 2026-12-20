/// An app Sift can offer to uninstall, and the files that belong to it.
library;

enum AppFileGroup { app, data, junk }

extension AppFileGroupX on AppFileGroup {
  String get title => switch (this) {
        AppFileGroup.app => 'The app',
        AppFileGroup.data => 'Settings & data',
        AppFileGroup.junk => 'Caches & temporary files',
      };

  String get blurb => switch (this) {
        AppFileGroup.app => 'Removing these is the uninstall itself.',
        AppFileGroup.data => 'Preferences, saved data and anything the app stored for itself.',
        AppFileGroup.junk => 'Caches, logs and leftovers the app rebuilds whenever it runs.',
      };
}

class InstalledApp {
  const InstalledApp({
    required this.id,
    required this.name,
    this.version = '',
    this.path,
    this.bytes,
    this.matchNames = const [],
    this.parts = const {},
  });

  /// Bundle id (Mac) or package name (Android).
  final String id;
  final String name;
  final String version;

  /// The .app bundle on a Mac.
  final String? path;

  /// Size of the app (plus its private data on Android), null until measured.
  final int? bytes;

  /// Folder names this app might use besides its id, e.g. "Slack".
  final List<String> matchNames;

  /// Android: what the system reports, e.g. {'app': …, 'data': …, 'cache': …}.
  final Map<String, int> parts;

  InstalledApp withBytes(int b) => InstalledApp(
        id: id,
        name: name,
        version: version,
        path: path,
        bytes: b,
        matchNames: matchNames,
        parts: parts,
      );
}

class AppFile {
  const AppFile({
    required this.id,
    required this.label,
    required this.group,
    required this.bytes,
    this.path,
    this.detail,
    this.files = 1,
    this.isDirectory = false,
    this.locked = false,
    this.unsure,
  });

  final String id;
  final String label;
  final AppFileGroup group;
  final int bytes;
  final String? path;
  final String? detail;
  final int files;
  final bool isDirectory;

  /// Always part of the uninstall (the app itself, or data the system removes with it).
  final bool locked;

  /// Why Sift isn't certain this belongs to the app. Unsure files start unpicked.
  final String? unsure;

  bool get startsPicked => locked || unsure == null;
}

class AppFiles {
  const AppFiles(this.files, {this.note});
  final List<AppFile> files;
  final String? note;
}

class UninstallReport {
  const UninstallReport({
    required this.appRemoved,
    this.freedBytes = 0,
    this.removed = 0,
    this.failed = 0,
    this.trashedBytes = 0,
    this.problem,
    this.canFix = false,
  });

  final bool appRemoved;
  final int freedBytes;
  final int removed;
  final int failed;

  /// Space that went to the Trash / Recycle Bin: it comes back once that's emptied.
  final int trashedBytes;

  /// Shown when the app couldn't be removed. Null when the user simply cancelled.
  final String? problem;
  final bool canFix;
}
