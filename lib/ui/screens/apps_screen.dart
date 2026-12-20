import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/installed_app.dart';
import '../../services/apps/app_manager.dart';
import '../../services/scanners/junk_scanner.dart';
import '../../services/storage_service.dart';
import '../../state/app_state.dart';
import '../../theme/sift_theme.dart';
import '../../utils/format.dart';
import '../widgets/ambient_background.dart';
import '../widgets/common.dart';
import '../widgets/sheet.dart';

/// Every installed app, biggest first. Tap one to see its files and uninstall it.
class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key, required this.manager});
  final AppManager manager;

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  List<InstalledApp>? _apps;
  String? _error;
  String _query = '';
  bool _bySize = true;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final apps = await widget.manager.listApps();
      if (_disposed) return;
      setState(() => _apps = apps);
      await _measureAll();
    } catch (e) {
      if (!_disposed) setState(() => _error = 'Sift couldn\'t list your apps this time.');
    }
  }

  /// Sizes arrive one by one; three apps are measured at a time.
  Future<void> _measureAll() async {
    final todo = [for (final a in _apps!) if (a.bytes == null) a.id];
    var next = 0;
    Future<void> worker() async {
      while (next < todo.length && !_disposed) {
        final id = todo[next++];
        final app = _apps!.firstWhere((a) => a.id == id, orElse: () => _apps!.first);
        if (app.id != id) continue;
        final b = await widget.manager.measure(app);
        if (_disposed) return;
        setState(() => _apps = [for (final a in _apps!) a.id == id ? a.withBytes(b) : a]);
      }
    }

    await Future.wait([worker(), worker(), worker()]);
  }

  Future<void> _open(InstalledApp app) async {
    final report = await Navigator.of(context).push<UninstallReport>(
      siftRoute(AppDetailScreen(manager: widget.manager, app: app)),
    );
    if (report == null || !report.appRemoved || !mounted) return;
    setState(() => _apps = [for (final a in _apps!) if (a.id != app.id) a]);
    final s = AppState.read(context);
    if (report.freedBytes > 0 && !widget.manager.isDemo) await s.recordUninstall(report);
    if (!mounted) return;
    final bin = widget.manager.trashName;
    final what = report.freedBytes == 0 && report.trashedBytes > 0
        ? 'Moved ${app.name} and its files to the $bin'
        : report.trashedBytes > 0
            ? 'Uninstalled ${app.name}, leftovers are in the $bin'
            : 'Uninstalled ${app.name}';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: SiftColors.surfaceHi,
      content: Text(
        '$what · ${formatBytes(report.freedBytes + report.trashedBytes)}'
        '${report.failed > 0 ? ' · ${plural(report.failed, 'file')} couldn\'t be removed' : ''}',
        style: SiftText.body(14, color: SiftColors.text),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = math.max(20.0, (width - 760) / 2);
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final a in _apps ?? const <InstalledApp>[])
        if (q.isEmpty || a.name.toLowerCase().contains(q) || a.id.toLowerCase().contains(q)) a,
    ];
    if (_bySize) shown.sort((a, b) => (b.bytes ?? -1).compareTo(a.bytes ?? -1));
    final measuring = _apps?.any((a) => a.bytes == null) ?? false;
    final total = (_apps ?? const []).fold<int>(0, (t, a) => t + (a.bytes ?? 0));

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 0),
                sliver: SliverList.list(
                  children: [
                    Row(children: [
                      RoundIconButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.pop(context)),
                    ]),
                    const SizedBox(height: 28),
                    const Eyebrow('Uninstall apps', color: SiftColors.lime),
                    const SizedBox(height: 10),
                    if (_apps == null && _error == null)
                      Text('Finding your apps…', style: SiftText.hero(40))
                    else if (_apps != null) ...[
                      Text(plural(_apps!.length, 'app'), style: SiftText.hero(40)),
                      const SizedBox(height: 6),
                      Text(
                        measuring ? 'Measuring… ${formatBytes(total)} so far' : '${formatBytes(total)} in total',
                        style: SiftText.body(14.5),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(widget.manager.howItWorks, style: SiftText.body(13.5, color: SiftColors.textFaint)),
                    const SizedBox(height: 20),
                    if (_apps != null)
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              onChanged: (v) => setState(() => _query = v),
                              style: SiftText.body(15, color: SiftColors.text),
                              cursorColor: SiftColors.lime,
                              decoration: InputDecoration(
                                hintText: 'Search apps',
                                hintStyle: SiftText.body(15, color: SiftColors.textFaint),
                                prefixIcon: const Icon(Icons.search_rounded, color: SiftColors.textDim),
                                filled: true,
                                fillColor: SiftColors.surface.withValues(alpha: 0.8),
                                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  borderSide: const BorderSide(color: SiftColors.stroke),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  borderSide: const BorderSide(color: SiftColors.stroke),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  borderSide: BorderSide(color: SiftColors.lime.withValues(alpha: 0.5)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          TextButton.icon(
                            onPressed: () => setState(() => _bySize = !_bySize),
                            icon: Icon(_bySize ? Icons.sort_rounded : Icons.sort_by_alpha_rounded,
                                size: 18, color: SiftColors.lime),
                            label: Text(_bySize ? 'Size' : 'Name',
                                style: SiftText.body(13.5, color: SiftColors.lime, weight: FontWeight.w500)),
                          ),
                        ],
                      ),
                    const SizedBox(height: 14),
                    if (_error != null) Text(_error!, style: SiftText.body(14, color: SiftColors.coral)),
                    if (_apps == null && _error == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: Center(child: CircularProgressIndicator(color: SiftColors.lime, strokeWidth: 2)),
                      ),
                    if (_apps != null && shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 30),
                        child: Center(
                          child: Text(_apps!.isEmpty ? 'No apps Sift can remove.' : 'No app matches "$_query".',
                              style: SiftText.body(14)),
                        ),
                      ),
                  ],
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 60),
                sliver: SliverList.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _AppRow(
                    app: shown[i],
                    manager: widget.manager,
                    onTap: () => _open(shown[i]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({required this.app, required this.manager, required this.onTap});
  final InstalledApp app;
  final AppManager manager;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SiftCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: onTap,
      child: Row(
        children: [
          AppIcon(app: app, manager: manager, size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.name, style: SiftText.title(15.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  app.version.isEmpty ? app.id : '${app.version} · ${app.id}',
                  style: SiftText.mono(11, color: SiftColors.textFaint, weight: FontWeight.w400),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          app.bytes == null
              ? const SizedBox.square(
                  dimension: 16, child: CircularProgressIndicator(strokeWidth: 1.6, color: SiftColors.textDim))
              : Text(formatBytes(app.bytes!), style: SiftText.mono(13.5)),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: SiftColors.textFaint),
        ],
      ),
    );
  }
}

/// The app's real icon when the platform gives one, a letter tile otherwise.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.app, required this.manager, this.size = 42});
  final InstalledApp app;
  final AppManager manager;
  final double size;

  static final _cache = <String, Future<Uint8List?>>{};

  @override
  Widget build(BuildContext context) {
    final letter = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: SiftColors.surfaceHi,
        borderRadius: BorderRadius.circular(size * 0.26),
        border: Border.all(color: SiftColors.stroke),
      ),
      child: Text(app.name.isEmpty ? '?' : app.name[0].toUpperCase(), style: SiftText.title(size * 0.42)),
    );
    return FutureBuilder<Uint8List?>(
      future: _cache.putIfAbsent(app.id, () => manager.icon(app)),
      builder: (_, snap) {
        final bytes = snap.data;
        if (bytes == null) return letter;
        return Image.memory(bytes, width: size, height: size, gaplessPlayback: true, filterQuality: FilterQuality.medium);
      },
    );
  }
}

/// One app: everything Sift found for it, grouped, with checkboxes. Pops with an UninstallReport.
class AppDetailScreen extends StatefulWidget {
  const AppDetailScreen({super.key, required this.manager, required this.app});
  final AppManager manager;
  final InstalledApp app;

  @override
  State<AppDetailScreen> createState() => _AppDetailScreenState();
}

class _AppDetailScreenState extends State<AppDetailScreen> {
  AppFiles? _found;
  final _picked = <String>{};
  bool _running = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final found = await widget.manager.findFiles(widget.app);
    final running = await widget.manager.isRunning(widget.app);
    if (!mounted) return;
    setState(() {
      _found = found;
      _running = running;
      _picked
        ..clear()
        ..addAll([for (final f in found.files) if (f.startsPicked) f.id]);
    });
  }

  List<AppFile> get _pickedFiles => [for (final f in _found?.files ?? const <AppFile>[]) if (_picked.contains(f.id)) f];

  void _toggle(AppFile f) {
    if (f.locked) return;
    setState(() => _picked.contains(f.id) ? _picked.remove(f.id) : _picked.add(f.id));
  }

  Future<void> _quit() async {
    setState(() => _busy = true);
    await widget.manager.quit(widget.app);
    final still = await widget.manager.isRunning(widget.app);
    if (!mounted) return;
    setState(() {
      _running = still;
      _busy = false;
    });
  }

  Future<void> _uninstall() async {
    final picked = _pickedFiles;
    final go = await showSiftSheet<bool>(
      context,
      (_) => _ConfirmUninstall(app: widget.app, files: picked, manager: widget.manager),
    );
    if (go != true || !mounted) return;
    if (await widget.manager.isRunning(widget.app)) {
      if (mounted) setState(() => _running = true);
      return;
    }
    setState(() => _busy = true);
    final report = await widget.manager.uninstall(widget.app, picked);
    if (!mounted) return;
    setState(() => _busy = false);
    if (report.appRemoved) {
      Navigator.pop(context, report);
    } else if (report.problem != null) {
      await showSiftSheet<void>(context, (_) => _Problem(report: report, manager: widget.manager));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final width = MediaQuery.sizeOf(context).width;
    final hPad = math.max(20.0, (width - 760) / 2);
    final files = _found?.files ?? const <AppFile>[];
    final total = files.fold<int>(0, (a, f) => a + f.bytes);
    final pickedBytes = _pickedFiles.fold<int>(0, (a, f) => a + f.bytes);

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              ListView(
                padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 170),
                children: [
                  Row(children: [
                    RoundIconButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.pop(context)),
                  ]),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      AppIcon(app: app, manager: widget.manager, size: 64),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(app.name, style: SiftText.hero(30), maxLines: 2, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Text(
                              app.version.isEmpty ? app.id : 'Version ${app.version} · ${app.id}',
                              style: SiftText.mono(11.5, color: SiftColors.textFaint, weight: FontWeight.w400),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  if (_found == null)
                    Row(children: [
                      const SizedBox.square(
                          dimension: 16, child: CircularProgressIndicator(strokeWidth: 1.8, color: SiftColors.lime)),
                      const SizedBox(width: 10),
                      Text('Looking for everything ${app.name} left around…', style: SiftText.body(14)),
                    ])
                  else ...[
                    Text(
                      '${formatBytes(total)} across ${plural(files.length, 'item')}',
                      style: SiftText.body(14.5),
                    ),
                    if (_running) ...[
                      const SizedBox(height: 14),
                      _Banner(
                        icon: Icons.play_circle_outline_rounded,
                        color: SiftColors.amber,
                        text: '${app.name} is open. Quit it before uninstalling, so nothing is half-removed.',
                        action: _busy ? null : 'Quit ${app.name}',
                        onAction: _quit,
                      ),
                    ],
                    if (_found!.note != null) ...[
                      const SizedBox(height: 14),
                      _Banner(icon: Icons.info_outline_rounded, color: SiftColors.sky, text: _found!.note!),
                    ],
                    for (final g in AppFileGroup.values)
                      if (files.any((f) => f.group == g)) ...[
                        const SizedBox(height: 22),
                        Eyebrow(g.title),
                        const SizedBox(height: 4),
                        Text(g.blurb, style: SiftText.body(12.5, color: SiftColors.textFaint)),
                        const SizedBox(height: 10),
                        SiftCard(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: [
                              for (final f in files.where((f) => f.group == g))
                                _FileRow(
                                  file: f,
                                  picked: _picked.contains(f.id),
                                  canReveal: widget.manager.canReveal,
                                  onTap: () => _toggle(f),
                                ),
                            ],
                          ),
                        ),
                      ],
                  ],
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _UninstallBar(
                  bytes: pickedBytes,
                  count: _picked.length,
                  busy: _busy,
                  onUninstall: _found == null || _running || _busy ? null : _uninstall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.file, required this.picked, required this.canReveal, required this.onTap});
  final AppFile file;
  final bool picked;
  final bool canReveal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detail = file.detail ??
        [
          if (file.path != null) JunkScanner.tildePath(file.path!),
          if (file.isDirectory) plural(file.files, 'file'),
        ].join(' · ');
    return InkWell(
      onTap: file.locked ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
        child: Row(
          children: [
            file.locked
                ? const SizedBox(
                    width: 24, child: Icon(Icons.lock_rounded, size: 16, color: SiftColors.textFaint))
                : CheckDot(value: picked, size: 20, onTap: onTap),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(file.label, style: SiftText.body(14, color: SiftColors.text)),
                      if (file.unsure != null) Pill(file.unsure!, color: SiftColors.amber),
                    ],
                  ),
                  if (detail.isNotEmpty)
                    Text(detail,
                        style: SiftText.mono(11, color: SiftColors.textFaint, weight: FontWeight.w400),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (canReveal && file.path != null)
              IconButton(
                tooltip: 'Show in folder',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.open_in_new_rounded, size: 16, color: SiftColors.textFaint),
                onPressed: () => StorageService.reveal(file.path!),
              ),
            const SizedBox(width: 6),
            Text(formatBytes(file.bytes), style: SiftText.mono(12.5, color: SiftColors.textDim)),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text, this.action, this.onAction});
  final IconData icon;
  final Color color;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return SiftCard(
      color: color.withValues(alpha: 0.08),
      borderColor: color.withValues(alpha: 0.3),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: SiftText.body(13.5, color: SiftColors.text))),
          if (action != null) ...[
            const SizedBox(width: 10),
            SiftButton(label: action!, height: 40, expand: false, ghost: true, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}

class _UninstallBar extends StatelessWidget {
  const _UninstallBar({required this.bytes, required this.count, required this.busy, required this.onUninstall});
  final int bytes;
  final int count;
  final bool busy;
  final VoidCallback? onUninstall;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Glass(
      child: Container(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottom),
        decoration: BoxDecoration(
          color: SiftColors.bg.withValues(alpha: 0.72),
          border: const Border(top: BorderSide(color: SiftColors.stroke)),
        ),
        child: ContentWidth(
          max: 720,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BytesText(bytes, size: 28, duration: const Duration(milliseconds: 350)),
                    const SizedBox(height: 2),
                    Text('${plural(count, 'item')} to remove', style: SiftText.body(13)),
                  ],
                ),
              ),
              busy
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: SizedBox.square(
                          dimension: 24, child: CircularProgressIndicator(strokeWidth: 2, color: SiftColors.lime)),
                    )
                  : SiftButton(
                      label: 'Uninstall',
                      icon: Icons.delete_sweep_rounded,
                      expand: false,
                      onPressed: onUninstall,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmUninstall extends StatelessWidget {
  const _ConfirmUninstall({required this.app, required this.files, required this.manager});
  final InstalledApp app;
  final List<AppFile> files;
  final AppManager manager;

  @override
  Widget build(BuildContext context) {
    final total = files.fold<int>(0, (a, f) => a + f.bytes);
    final extra = files.where((f) => !f.locked).toList();
    final unsure = extra.where((f) => f.unsure != null).length;
    final bin = manager.trashName;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Uninstall ${app.name}?', style: SiftText.hero(30)),
          const SizedBox(height: 6),
          Text(
            extra.isEmpty
                ? 'Just the app · ${formatBytes(total)}'
                : 'The app and ${plural(extra.length, 'item')} it left behind · ${formatBytes(total)}',
            style: SiftText.body(14.5),
          ),
          const SizedBox(height: 16),
          for (final g in AppFileGroup.values)
            if (files.any((f) => f.group == g))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('${g.title} · ${files.where((f) => f.group == g).length}',
                          style: SiftText.body(14.5, color: SiftColors.text)),
                    ),
                    Text(
                      formatBytes(files.where((f) => f.group == g).fold(0, (a, f) => a + f.bytes)),
                      style: SiftText.mono(13.5),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 8),
          if (manager.isDemo)
            const _Warn('Preview mode: nothing will actually be removed.', SiftColors.sky)
          else ...[
            if (unsure > 0)
              _Warn('${plural(unsure, 'item')} matched only by name or a related id. Make sure they belong to ${app.name}.',
                  SiftColors.amber),
            _Warn(switch (bin) {
              'Recycle Bin' => 'The app\'s own uninstaller runs first, and Windows may ask for permission. '
                  'Leftovers go to the Recycle Bin only after the app is gone.',
              'Trash' => 'Everything goes to the Trash. You can put it back until you empty the Trash.',
              _ => 'Android will ask you to confirm. Sift removes the files only after the app is gone, '
                  'and those files are deleted for good.',
            }, SiftColors.textDim),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SiftButton(label: 'Not yet', ghost: true, onPressed: () => Navigator.pop(context, false)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SiftButton(
                  label: 'Uninstall',
                  icon: Icons.delete_sweep_rounded,
                  onPressed: () => Navigator.pop(context, true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.report, required this.manager});
  final UninstallReport report;
  final AppManager manager;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Nothing was removed', style: SiftText.hero(28)),
        const SizedBox(height: 10),
        Text(report.problem!, style: SiftText.body(14.5)),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: SiftButton(label: 'Close', ghost: true, onPressed: () => Navigator.pop(context))),
            if (report.canFix) ...[
              const SizedBox(width: 12),
              Expanded(
                child: SiftButton(
                  label: 'Open Settings',
                  onPressed: () {
                    manager.fixProblem();
                    Navigator.pop(context);
                  },
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Warn extends StatelessWidget {
  const _Warn(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Icon(Icons.info_outline_rounded, size: 15, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: SiftText.body(13, color: color))),
          ],
        ),
      );
}
