import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

import '../models/device.dart';

class DeviceService {
  static Future<DeviceProfile> load() async {
    final info = DeviceInfoPlugin();
    try {
      if (kIsWeb) return _demo('Browser');
      if (Platform.isIOS) {
        final i = await info.iosInfo;
        return DeviceProfile(
          kind: DeviceKind.iphone,
          name: i.name,
          model: i.modelName.isNotEmpty ? i.modelName : i.model,
          os: 'iOS ${i.systemVersion}',
        );
      }
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        final brand = a.manufacturer.isEmpty
            ? ''
            : '${a.manufacturer[0].toUpperCase()}${a.manufacturer.substring(1)} ';
        return DeviceProfile(
          kind: DeviceKind.android,
          name: a.model,
          model: '$brand${a.model}',
          os: 'Android ${a.version.release}',
          androidSdk: a.version.sdkInt,
        );
      }
      if (Platform.isMacOS) {
        final m = await info.macOsInfo;
        return DeviceProfile(
          kind: DeviceKind.mac,
          name: m.computerName,
          model: m.modelName.isNotEmpty ? m.modelName : m.model,
          os: 'macOS ${m.majorVersion}.${m.minorVersion}',
        );
      }
      if (Platform.isWindows) {
        final w = await info.windowsInfo;
        return DeviceProfile(
          kind: DeviceKind.windows,
          name: w.computerName,
          model: w.productName.isNotEmpty ? w.productName : 'Windows PC',
          os: w.displayVersion.isNotEmpty ? 'Windows ${w.displayVersion}' : 'Windows',
        );
      }
      return _demo(Platform.operatingSystem);
    } catch (_) {
      if (!kIsWeb && Platform.isIOS) {
        return const DeviceProfile(kind: DeviceKind.iphone, name: 'iPhone', model: 'iPhone', os: 'iOS');
      }
      if (!kIsWeb && Platform.isAndroid) {
        return const DeviceProfile(kind: DeviceKind.android, name: 'Android', model: 'Android phone', os: 'Android', androidSdk: 30);
      }
      if (!kIsWeb && Platform.isMacOS) {
        return const DeviceProfile(kind: DeviceKind.mac, name: 'Mac', model: 'Mac', os: 'macOS');
      }
      if (!kIsWeb && Platform.isWindows) {
        return const DeviceProfile(kind: DeviceKind.windows, name: 'Windows PC', model: 'Windows PC', os: 'Windows');
      }
      return _demo('Unknown');
    }
  }

  static DeviceProfile _demo(String os) =>
      DeviceProfile(kind: null, name: 'Demo device', model: 'Preview mode', os: os);
}
