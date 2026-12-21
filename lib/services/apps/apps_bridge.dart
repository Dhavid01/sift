import 'package:flutter/services.dart';

/// Native calls for the uninstaller, on the same channel as StorageService.
class AppsBridge {
  static const _ch = MethodChannel('sift/storage');

  static Future<List<Map<String, dynamic>>> listApps() async {
    final raw = await _ch.invokeListMethod<Map<dynamic, dynamic>>('listApps') ?? const [];
    return [for (final m in raw) m.cast<String, dynamic>()];
  }

  static Future<Uint8List?> icon(String key) async {
    try {
      return await _ch.invokeMethod<Uint8List>('appIcon', {'key': key});
    } catch (_) {
      return null;
    }
  }

  // Mac

  static Future<Set<String>> runningApps() async {
    try {
      return {...?await _ch.invokeListMethod<String>('runningApps')};
    } catch (_) {
      return {};
    }
  }

  static Future<void> quitApp(String id) async {
    try {
      await _ch.invokeMethod('quitApp', {'id': id});
    } catch (_) {}
  }

  /// Moves paths to the Trash; returns the ones that made it.
  static Future<Set<String>> trash(List<String> paths) async {
    if (paths.isEmpty) return {};
    try {
      return {...?await _ch.invokeListMethod<String>('trash', {'paths': paths})};
    } catch (_) {
      return {};
    }
  }

  /// Trashes an app bundle, asking for the admin password if root owns it.
  /// "trashed", "cancelled", "blocked" (App Management) or "failed".
  static Future<String> trashApp(String path, String name) async {
    try {
      return await _ch.invokeMethod<String>('trashApp', {'path': path, 'name': name}) ?? 'failed';
    } catch (_) {
      return 'failed';
    }
  }

  static Future<void> openAppManagement() async {
    try {
      await _ch.invokeMethod('openAppManagement');
    } catch (_) {}
  }

  // Android

  /// Shows Android's uninstall prompt; true once the app is gone.
  static Future<bool> uninstall(String id) async {
    try {
      return await _ch.invokeMethod<bool>('uninstall', {'id': id}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isInstalled(String id) async {
    try {
      return await _ch.invokeMethod<bool>('isInstalled', {'id': id}) ?? true;
    } catch (_) {
      return true;
    }
  }
}
