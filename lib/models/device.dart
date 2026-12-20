enum DeviceKind { iphone, android, mac, windows }

extension DeviceKindX on DeviceKind {
  String get label => switch (this) {
        DeviceKind.iphone => 'iPhone',
        DeviceKind.android => 'Android',
        DeviceKind.mac => 'Mac',
        DeviceKind.windows => 'Windows PC',
      };

  String get tagline => switch (this) {
        DeviceKind.iphone => 'Screenshots, big videos, burst shots and Sift\'s own cache.',
        DeviceKind.android => 'Caches, WhatsApp leftovers, APKs, duplicates, old downloads and more.',
        DeviceKind.mac => 'App caches, logs, Trash, installers, dev junk and duplicates.',
        DeviceKind.windows => 'Temp files, browser caches, crash dumps, installers, dev junk and duplicates.',
      };
}

class DeviceProfile {
  const DeviceProfile({
    required this.kind,
    required this.name,
    required this.model,
    required this.os,
    this.androidSdk,
  });

  /// The kind of device Sift is running on, or null on unsupported platforms (demo mode).
  final DeviceKind? kind;
  final String name;
  final String model;
  final String os;
  final int? androidSdk;

  bool get isDemo => kind == null;
}
