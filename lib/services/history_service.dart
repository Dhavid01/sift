import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class CleanRecord {
  const CleanRecord({required this.at, required this.bytes, required this.items});

  final DateTime at;
  final int bytes;
  final int items;

  Map<String, dynamic> toJson() => {'at': at.millisecondsSinceEpoch, 'bytes': bytes, 'items': items};

  static CleanRecord fromJson(Map<String, dynamic> j) => CleanRecord(
        at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
        bytes: j['bytes'] as int,
        items: j['items'] as int,
      );
}

class HistoryService {
  HistoryService(this._prefs);
  final SharedPreferences _prefs;

  static Future<HistoryService> open() async => HistoryService(await SharedPreferences.getInstance());

  List<CleanRecord> load() {
    final raw = _prefs.getString('history');
    if (raw == null) return [];
    try {
      return [
        for (final j in jsonDecode(raw) as List) CleanRecord.fromJson(j as Map<String, dynamic>),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> save(List<CleanRecord> records) =>
      _prefs.setString('history', jsonEncode([for (final r in records.take(30)) r.toJson()]));

  String? get chosenDevice => _prefs.getString('device');
  Future<void> setChosenDevice(String kind) => _prefs.setString('device', kind);
}
