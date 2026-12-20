import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'windows_shell.dart';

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

  static bool get _windows => !kIsWeb && Platform.isWindows;

  static Future<StorageInfo?> read() async {
    if (_windows) {
      final out = await WindowsShell.psText(r'$d = Get-PSDrive C; "$($d.Used) $($d.Free)"');
      final parts = out.split(' ');
      final used = int.tryParse(parts.first), free = parts.length > 1 ? int.tryParse(parts[1]) : null;
      return used == null || free == null ? null : StorageInfo(total: used + free, free: free);
    }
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
    if (_windows) {
      try {
        await Process.run('explorer.exe', ['/select,$path']);
      } catch (_) {}
      return;
    }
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
