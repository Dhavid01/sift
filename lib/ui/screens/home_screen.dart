import 'package:flutter/material.dart';

import '../../brand/device_glyph.dart';
import '../../brand/sift_logo.dart';
import '../../models/device.dart';
import '../../models/junk.dart';
import '../../services/scanners/junk_scanner.dart';
import '../../state/app_state.dart';
import '../../theme/sift_theme.dart';
import '../../utils/format.dart';
import '../widgets/access_steps_sheet.dart';
import '../widgets/ambient_background.dart';
import '../widgets/common.dart';
import '../widgets/sheet.dart';
import '../widgets/storage_ring.dart';
import 'apps_screen.dart';
import 'device_select_screen.dart';
import 'scan_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _scan(BuildContext context) async {
    final s = AppState.read(context);
    final needs = await s.scanner.pendingAccess();
    if (needs.isNotEmpty && context.mounted) {
      final go = await showSiftSheet<bool>(
        context,
        (_) => _AccessSheet(needs: needs),
      );
      if (go != true) return;
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(siftRoute(const ScanScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    final kind = s.chosen ?? s.device.kind ?? DeviceKind.iphone;

    final hero = Column(
      children: [
        StorageRing(
          info: s.storage,
          size: wide ? 340 : (width - 60).clamp(220, 310).toDouble(),
        ),
        const SizedBox(height: 6),
        Text(
          s.device.isDemo
              ? 'Preview · ${kind.label}'
              : '${s.device.model} · ${s.device.os}',
          style: SiftText.body(13.5, color: SiftColors.textFaint),
        ),
        const SizedBox(height: 26),
        _ScanButton(onTap: () => _scan(context)),
        if (s.apps != null) ...[
          const SizedBox(height: 12),
          SiftButton(
            label: 'Uninstall apps',
            icon: Icons.apps_rounded,
            ghost: true,
            height: 52,
            onPressed: () => Navigator.of(context).push(siftRoute(AppsScreen(manager: s.apps!))),
          ),
        ],
      ],
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Stats(state: s),
        const SizedBox(height: 28),
        Eyebrow('On this ${kind.label}, Sift looks for'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final k in s.scanner.plannedKinds) _KindChip(k)],
        ),
        if (s.scanner.platformNote != null) ...[
          const SizedBox(height: 16),
          _Note(s.scanner.platformNote!),
        ],
        const SizedBox(height: 28),
        const Eyebrow('Recent cleanups'),
        const SizedBox(height: 12),
        _History(state: s),
        const SizedBox(height: 20),
      ],
    );

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: SiftColors.lime,
            backgroundColor: SiftColors.surfaceHi,
            onRefresh: s.refreshStorage,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                ContentWidth(
                  max: wide ? 1100 : 640,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TopBar(kind: kind, state: s),
                      SizedBox(height: wide ? 40 : 20),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: hero),
                            const SizedBox(width: 48),
                            Expanded(flex: 6, child: details),
                          ],
                        )
                      else ...[
                        hero,
                        const SizedBox(height: 32),
                        details,
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.kind, required this.state});
  final DeviceKind kind;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SiftWordmark(height: 22),
        const Spacer(),
        Material(
          color: SiftColors.surfaceHi.withValues(alpha: 0.7),
          shape: const StadiumBorder(
            side: BorderSide(color: SiftColors.stroke),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () =>
                Navigator.of(context)
                    .push(siftRoute(const DeviceSelectScreen(fromHome: true))),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DeviceGlyph(kind: kind, size: 22, glow: 1),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text(
                      state.device.isDemo ? kind.label : state.device.name,
                      style: SiftText.title(13.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: SiftColors.textDim,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ScanButton extends StatefulWidget {
  const _ScanButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_ScanButton> createState() => _ScanButtonState();
}

class _ScanButtonState extends State<_ScanButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();
  bool _down = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 120),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) {
            final t = Curves.easeOut.transform(_c.value);
            return Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Transform.scale(
                    scaleX: 1 + 0.06 * t,
                    scaleY: 1 + 0.3 * t,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(40),
                        border: Border.all(
                          color: SiftColors.lime.withValues(
                            alpha: 0.5 * (1 - t),
                          ),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                child!,
              ],
            );
          },
          child: Container(
            height: 76,
            padding: const EdgeInsets.fromLTRB(28, 0, 10, 0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(40),
              gradient: SiftColors.limeGradient,
              boxShadow: [
                BoxShadow(
                  color: SiftColors.lime.withValues(alpha: 0.3),
                  blurRadius: 34,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scan for junk',
                        style: SiftText.title(19, color: SiftColors.ink),
                      ),
                      Text(
                        'Nothing is deleted until you say so',
                        style: SiftText.body(
                          12.5,
                          color: SiftColors.ink.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: SiftColors.ink,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: SiftColors.lime,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final last = state.history.isEmpty ? null : state.history.first;
    return Row(
      children: [
        Expanded(
          child: SiftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Freed so far'),
                const SizedBox(height: 10),
                BytesText(
                  state.lifetimeFreed,
                  size: 28,
                  color: SiftColors.lime,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SiftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Last clean'),
                const SizedBox(height: 10),
                Text(
                  last == null ? 'Never' : timeAgo(last.at),
                  style: SiftText.hero(28),
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip(this.kind);
  final JunkKind kind;

  @override
  Widget build(BuildContext context) {
    final i = kind.info;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        color: SiftColors.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: SiftColors.stroke),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(i.icon, size: 16, color: i.color),
          const SizedBox(width: 8),
          Text(i.title, style: SiftText.body(13.5, color: SiftColors.text)),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return SiftCard(
      padding: const EdgeInsets.all(14),
      color: SiftColors.sky.withValues(alpha: 0.06),
      borderColor: SiftColors.sky.withValues(alpha: 0.18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: SiftColors.sky,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: SiftText.body(13.5))),
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    if (state.history.isEmpty) {
      return SiftCard(
        child: Row(
          children: [
            const IconBubble(icon: Icons.spa_rounded, color: SiftColors.mint),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'No cleanups yet. Run your first scan and see what\'s hiding.',
                style: SiftText.body(14),
              ),
            ),
          ],
        ),
      );
    }
    return SiftCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final (i, r) in state.history.take(5).indexed) ...[
            if (i > 0)
              const Divider(
                height: 1,
                indent: 18,
                endIndent: 18,
                color: SiftColors.stroke,
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: SiftColors.lime,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${shortDate(r.at)} · ${plural(r.items, 'item')}',
                      style: SiftText.body(14, color: SiftColors.text),
                    ),
                  ),
                  Text(
                    formatBytes(r.bytes),
                    style: SiftText.mono(14, color: SiftColors.lime),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccessSheet extends StatefulWidget {
  const _AccessSheet({required this.needs});
  final List<AccessNeed> needs;

  @override
  State<_AccessSheet> createState() => _AccessSheetState();
}

class _AccessSheetState extends State<_AccessSheet> {
  final _granted = <int>{};

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: SiftMark(size: 56)),
        const SizedBox(height: 16),
        Text(
          'Let Sift see a little more',
          style: SiftText.hero(26),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Sift only reads file names and sizes. Nothing leaves your device, and nothing is deleted without you.',
          style: SiftText.body(14),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        for (final (i, n) in widget.needs.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SiftCard(
              color: SiftColors.surfaceHi,
              child: Row(
                children: [
                  const IconBubble(
                    icon: Icons.folder_open_rounded,
                    color: SiftColors.lime,
                    size: 40,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.title, style: SiftText.title(15)),
                        const SizedBox(height: 2),
                        Text(n.description, style: SiftText.body(13)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _granted.contains(i)
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: SiftColors.lime,
                        )
                      : SiftButton(
                          label: 'Allow',
                          height: 38,
                          expand: false,
                          onPressed: () async {
                            final scanner = AppState.read(context).scanner;
                            final steps = scanner.accessSteps;
                            final bool ok;
                            if (steps.isNotEmpty) {
                              // macOS: Full Disk Access can't be requested, only explained.
                              ok = await showAccessSteps(
                                context,
                                steps: steps,
                                open: () async => n.request(),
                                check: () async =>
                                    (await scanner.pendingAccess()).isEmpty,
                              );
                            } else {
                              ok = await n.request();
                            }
                            if (ok && mounted) setState(() => _granted.add(i));
                          },
                        ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        SiftButton(
          label: 'Start scan',
          icon: Icons.auto_awesome_rounded,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    );
  }
}
