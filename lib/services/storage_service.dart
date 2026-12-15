import 'package:flutter/services.dart';

class StorageInfo {
  const StorageInfo({required this.total, required this.free});
  final int total;
  final int free;
  int get used => (total - free).clamp(0, total);
  double get usedFraction => total == 0 ? 0 : used / total;
}

/// Talks to the small native bridge in AppDelegate / MainActivity / MainFlutterWindow.
class StorageService {
  static const _ch = MethodChannel('sift/storage');

  static Future<StorageInfo?> read() async {
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('getStorage');
      if (m == null) return null;
      return StorageInfo(total: (m['total'] as num).toInt(), free: (m['free'] as num).toInt());
    } catch (_) {
      return null;
    }
  }

  static Future<String?> externalRoot() async {
    try {
      return await _ch.invokeMethod<String>('externalRoot');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasAllFilesAccess() async {
    try {
      return await _ch.invokeMethod<bool>('hasAllFilesAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Android: opens the "All files access" screen and resolves when the user returns.
  static Future<bool> requestAllFilesAccess() async {
    try {
      return await _ch.invokeMethod<bool>('requestAllFilesAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openAppSettings() async {
    try {
      await _ch.invokeMethod('openAppSettings');
    } catch (_) {}
  }

  static Future<void> reveal(String path) async {
    try {
      await _ch.invokeMethod('reveal', {'path': path});
    } catch (_) {}
  }

  /// macOS: where the running Sift.app lives (what has to be added to Full Disk Access).
  static Future<String?> appPath() async {
    try {
      return await _ch.invokeMethod<String>('appPath');
    } catch (_) {
      return null;
    }
  }

  static Future<void> openFullDiskAccess() async {
    try {
      await _ch.invokeMethod('openFullDiskAccess');
    } catch (_) {}
  }
}
