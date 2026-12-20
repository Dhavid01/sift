import 'package:flutter/widgets.dart';

import '../models/device.dart';
import '../models/installed_app.dart';
import '../models/junk.dart';
import '../services/apps/app_manager.dart';
import '../services/device_service.dart';
import '../services/history_service.dart';
import '../services/scanners/junk_scanner.dart';
import '../services/storage_service.dart';

class AppState extends ChangeNotifier {
  late DeviceProfile device;
  late JunkScanner scanner;

  /// Null where apps can't be uninstalled (iPhone).
  AppManager? apps;
  late HistoryService _history;
  StorageInfo? storage;
  List<CleanRecord> history = [];
  DeviceKind? chosen;
  bool ready = false;

  ScanResult? scan;
  final Set<String> selected = {};

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;

  Future<void> init() async {
    device = await DeviceService.load();
    _history = await HistoryService.open();
    history = _history.load();
    final saved = _history.chosenDevice;
    final savedKind = DeviceKind.values.where((k) => k.name == saved).firstOrNull;
    // Only the device Sift is running on can be cleaned (any device in preview mode).
    if (savedKind != null && (device.isDemo || savedKind == device.kind)) chosen = savedKind;
    scanner = JunkScanner.forDevice(device, demoAs: chosen);
    apps = AppManager.forDevice(device, demoAs: chosen);
    await refreshStorage();
    ready = true;
    notifyListeners();
  }

  bool canChoose(DeviceKind k) => device.isDemo || device.kind == k;

  Future<void> choose(DeviceKind k) async {
    chosen = k;
    scanner = JunkScanner.forDevice(device, demoAs: k);
    apps = AppManager.forDevice(device, demoAs: k);
    await _history.setChosenDevice(k.name);
    notifyListeners();
  }

  Future<void> refreshStorage() async {
    storage = await StorageService.read() ??
        (device.isDemo ? const StorageInfo(total: 256000000000, free: 41800000000) : null);
    notifyListeners();
  }

  int get lifetimeFreed => history.fold(0, (a, r) => a + r.bytes);

  // Scan results & selection

  void setScan(ScanResult r) {
    scan = r;
    selected
      ..clear()
      ..addAll([
        for (final c in r.categories)
          for (final i in c.items)
            if (_startsPicked(i)) i.id,
      ]);
    notifyListeners();
  }

  void replaceCategory(CategoryResult c) {
    if (scan == null) return;
    scan = scan!.replace(c);
    selected.addAll([for (final i in c.items) if (_startsPicked(i)) i.id]);
    notifyListeners();
  }

  static bool _startsPicked(JunkItem i) => i.preselect ?? i.kind.info.safety == Safety.safe;

  bool isSelected(JunkItem i) => selected.contains(i.id);

  void toggle(JunkItem i) {
    if (!selected.remove(i.id)) selected.add(i.id);
    notifyListeners();
  }

  /// null = some selected.
  bool? categoryState(CategoryResult c) {
    if (c.items.isEmpty) return false;
    final n = c.items.where(isSelected).length;
    if (n == 0) return false;
    if (n == c.items.length) return true;
    return null;
  }

  void toggleCategory(CategoryResult c) {
    if (categoryState(c) == true) {
      selected.removeAll(c.items.map((i) => i.id));
    } else {
      selected.addAll(c.items.map((i) => i.id));
    }
    notifyListeners();
  }

  void selectAll(bool on) {
    selected.clear();
    if (on && scan != null) selected.addAll(scan!.allItems.map((i) => i.id));
    notifyListeners();
  }

  List<JunkItem> get selectedItems =>
      scan == null ? const [] : scan!.allItems.where(isSelected).toList();

  int get selectedBytes => selectedItems.fold(0, (a, b) => a + b.bytes);

  /// Uninstalls that really freed space (not ones that only went to the Trash).
  Future<void> recordUninstall(UninstallReport r) async {
    history = [CleanRecord(at: DateTime.now(), bytes: r.freedBytes, items: r.removed), ...history];
    await _history.save(history);
    await refreshStorage();
  }

  Future<void> recordClean(CleanReport r) async {
    history = [CleanRecord(at: DateTime.now(), bytes: r.freedBytes, items: r.deleted), ...history];
    await _history.save(history);
    scan = null;
    selected.clear();
    await refreshStorage();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
}
