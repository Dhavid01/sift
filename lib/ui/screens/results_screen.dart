import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/junk.dart';
import '../../state/app_state.dart';
import '../../theme/sift_theme.dart';
import '../../utils/format.dart';
import '../widgets/access_steps_sheet.dart';
import '../widgets/ambient_background.dart';
import '../widgets/common.dart';
import '../widgets/media_thumb.dart';
import '../widgets/sheet.dart';
import 'cleaning_screen.dart';
import 'scan_screen.dart';

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  final _expanded = <JunkKind>{};
  final _busy = <JunkKind>{};

  late final AppLifecycleListener _life = AppLifecycleListener(onResume: _recheckLocked);

  @override
  void initState() {
    super.initState();
    _life;
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  /// Back from System Settings: quietly retry anything that was waiting on a permission.
  Future<void> _recheckLocked() async {
    final s = AppState.read(context);
    final locked = s.scan?.categories.where((c) => c.needsAccess && c.items.isEmpty).toList() ?? [];
    for (final c in locked) {
      final again = await s.scanner.rescan(c.kind);
      if (!again.needsAccess) s.replaceCategory(again);
    }
  }

  Future<void> _grant(CategoryResult c) async {
    final s = AppState.read(context);
    final steps = s.scanner.accessSteps;
    if (steps.isNotEmpty) {
      final ok = await showAccessSteps(
        context,
        steps: steps,
        open: () => s.scanner.requestAccess(c.kind),
        check: () async => !(await s.scanner.rescan(c.kind)).needsAccess,
      );
      if (!ok || !mounted) return;
      setState(() => _busy.add(c.kind));
      s.replaceCategory(await s.scanner.rescan(c.kind));
      if (mounted) setState(() => _busy.remove(c.kind));
      return;
    }
    setState(() => _busy.add(c.kind));
    final ok = await s.scanner.requestAccess(c.kind);
    if (ok) {
      s.replaceCategory(await s.scanner.rescan(c.kind));
    } else {
      // The user may have flipped the switch in Settings; try once more.
      final again = await s.scanner.rescan(c.kind);
      if (!again.needsAccess) s.replaceCategory(again);
    }
    if (mounted) setState(() => _busy.remove(c.kind));
  }

  Future<void> _clean() async {
    final s = AppState.read(context);
    final items = s.selectedItems;
    if (items.isEmpty) return;
    final go = await showSiftSheet<bool>(context, (_) => _ConfirmSheet(items: items));
    if (go != true || !mounted) return;
    await Navigator.of(context).push(siftRoute(CleaningScreen(items: items)));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final scan = s.scan;
    if (scan == null) return const Scaffold(body: AmbientBackground(child: SizedBox.expand()));

    final width = MediaQuery.sizeOf(context).width;
    final hPad = math.max(20.0, (width - 760) / 2);
    final found = [...scan.categories.where((c) => c.items.isNotEmpty)]
      ..sort((a, b) => b.bytes.compareTo(a.bytes));
    final locked = scan.categories.where((c) => c.items.isEmpty && c.needsAccess).toList();
    final clean = scan.categories.where((c) => c.items.isEmpty && !c.needsAccess).toList();

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 0),
                    sliver: SliverList.list(
                      children: [
                        Row(
                          children: [
                            RoundIconButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.pop(context)),
                            const Spacer(),
                            RoundIconButton(
                              icon: Icons.refresh_rounded,
                              tooltip: 'Scan again',
                              onTap: () => Navigator.of(context).pushReplacement(siftRoute(const ScanScreen())),
                            ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        if (found.isEmpty)
                          _AllClean(locked: locked.isNotEmpty)
                        else ...[
                          const Eyebrow('Sift found', color: SiftColors.lime),
                          const SizedBox(height: 10),
                          BytesText(scan.totalBytes, size: 64),
                          const SizedBox(height: 8),
                          Text(
                            '${plural(scan.totalItems, 'item')} across ${plural(found.length, 'category', 'categories')} · '
                            'scanned in ${(scan.took.inMilliseconds / 1000).toStringAsFixed(1)}s',
                            style: SiftText.body(14.5),
                          ),
                          const SizedBox(height: 22),
                          _Distribution(categories: found, total: scan.totalBytes),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(child: Eyebrow('Pick what to clear')),
                              TextButton(
                                onPressed: () => s.selectAll(s.selected.length != scan.totalItems),
                                child: Text(
                                  s.selected.length == scan.totalItems ? 'Select none' : 'Select all',
                                  style: SiftText.body(13.5, color: SiftColors.lime, weight: FontWeight.w500),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                        ],
                      ],
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    sliver: SliverList.separated(
                      itemCount: found.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) {
                        final c = found[i];
                        return _CategoryCard(
                          category: c,
                          expanded: _expanded.contains(c.kind),
                          onExpand: () => setState(() {
                            if (!_expanded.remove(c.kind)) _expanded.add(c.kind);
                          }),
                        );
                      },
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 170),
                    sliver: SliverList.list(
                      children: [
                        for (final c in locked)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _LockedCard(category: c, busy: _busy.contains(c.kind), onGrant: () => _grant(c)),
                          ),
                        if (clean.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          const Eyebrow('Already spotless'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final c in clean)
                                Pill(c.kind.info.title, color: SiftColors.mint, icon: Icons.check_rounded),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (found.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _CleanBar(onClean: _clean),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllClean extends StatelessWidget {
  const _AllClean({required this.locked});
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IconBubble(icon: Icons.spa_rounded, color: SiftColors.mint, size: 64),
        const SizedBox(height: 20),
        Text('Squeaky clean.', style: SiftText.hero(44)),
        const SizedBox(height: 10),
        Text(
          locked
              ? 'Nothing to clear where Sift could look. Give it access below to dig deeper.'
              : 'Sift couldn\'t find any junk worth clearing. Check back in a week or two.',
          style: SiftText.body(15.5),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _Distribution extends StatelessWidget {
  const _Distribution({required this.categories, required this.total});
  final List<CategoryResult> categories;
  final int total;

  @override
  Widget build(BuildContext context) {
    final shown = categories.where((c) => c.bytes > 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 14,
            child: Row(
              children: [
                for (final (i, c) in shown.indexed)
                  Expanded(
                    flex: math.max(1, (c.bytes / math.max(total, 1) * 1000).round()),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: Duration(milliseconds: 500 + i * 120),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Container(
                        margin: const EdgeInsets.only(right: 2),
                        color: c.kind.info.color.withValues(alpha: 0.9 * v),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final c in shown)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: c.kind.info.color, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(width: 6),
                  Text(c.kind.info.title, style: SiftText.body(12.5)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _CategoryCard extends StatefulWidget {
  const _CategoryCard({required this.category, required this.expanded, required this.onExpand});
  final CategoryResult category;
  final bool expanded;
  final VoidCallback onExpand;

  @override
  State<_CategoryCard> createState() => _CategoryCardState();
}

class _CategoryCardState extends State<_CategoryCard> {
  int _limit = 40;

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final c = widget.category;
    final info = c.kind.info;
    final state = s.categoryState(c);
    final selCount = c.items.where(s.isSelected).length;

    final header = InkWell(
      onTap: widget.onExpand,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            IconBubble(icon: info.icon, color: info.color),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(info.title, style: SiftText.title(16)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        selCount == 0 ? plural(c.items.length, 'item') : '$selCount of ${c.items.length} picked',
                        style: SiftText.body(13),
                      ),
                      info.safety == Safety.safe
                          ? const Pill('Safe', color: SiftColors.mint, icon: Icons.verified_rounded)
                          : const Pill('Review', color: SiftColors.amber, icon: Icons.visibility_rounded),
                    ],
                  ),
                ],
              ),
            ),
            Text(formatBytes(c.bytes), style: SiftText.mono(15)),
            AnimatedRotation(
              turns: widget.expanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 220),
              child: const Icon(Icons.expand_more_rounded, color: SiftColors.textDim),
            ),
            CheckDot(value: state, onTap: () => s.toggleCategory(c)),
          ],
        ),
      ),
    );

    Widget body = const SizedBox(width: double.infinity);
    if (widget.expanded) {
      final shown = c.items.take(_limit).toList();
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1, color: SiftColors.stroke),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(info.blurb, style: SiftText.body(13)),
          ),
          if (c.note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 15, color: SiftColors.amber),
                  const SizedBox(width: 6),
                  Expanded(child: Text(c.note!, style: SiftText.body(12.5, color: SiftColors.amber))),
                ],
              ),
            ),
          if (info.isMedia)
            Padding(
              padding: const EdgeInsets.all(12),
              child: LayoutBuilder(
                builder: (_, box) {
                  final cols = (box.maxWidth / 110).floor().clamp(3, 7);
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                    ),
                    itemCount: shown.length,
                    itemBuilder: (_, i) => _MediaTile(item: shown[i], seed: i),
                  );
                },
              ),
            )
          else
            for (final item in shown) _ItemRow(item: item),
          if (c.items.length > _limit)
            TextButton(
              onPressed: () => setState(() => _limit += 80),
              child: Text(
                'Show ${math.min(80, c.items.length - _limit)} more',
                style: SiftText.body(13.5, color: SiftColors.lime),
              ),
            ),
          const SizedBox(height: 8),
        ],
      );
    }

    return SiftCard(
      padding: EdgeInsets.zero,
      borderColor: state != false ? info.color.withValues(alpha: 0.35) : null,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(children: [header, body]),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});
  final JunkItem item;

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final on = s.isSelected(item);
    return InkWell(
      onTap: () => s.toggle(item),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 16, 4),
        child: Row(
          children: [
            CheckDot(value: on, size: 20, onTap: () => s.toggle(item)),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title,
                      style: SiftText.body(14, color: SiftColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (item.detail != null)
                    Text(item.detail!,
                        style: SiftText.mono(11, color: SiftColors.textFaint, weight: FontWeight.w400),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (s.scanner.canReveal && item.path != null)
              IconButton(
                tooltip: 'Show in Finder',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.open_in_new_rounded, size: 16, color: SiftColors.textFaint),
                onPressed: () => s.scanner.reveal(item.path!),
              ),
            const SizedBox(width: 6),
            Text(
              item.kind == JunkKind.emptyFolders ? 'empty' : formatBytes(item.bytes),
              style: SiftText.mono(12.5, color: SiftColors.textDim),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({required this.item, required this.seed});
  final JunkItem item;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final on = s.isSelected(item);
    return GestureDetector(
      onTap: () => s.toggle(item),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? SiftColors.lime : Colors.transparent, width: 2.2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedScale(
                scale: on ? 0.94 : 1,
                duration: const Duration(milliseconds: 180),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(on ? 10 : 0),
                  child: MediaThumb(assetId: item.assetId!, seed: seed),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 14, 6, 5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: 0.7)],
                    ),
                  ),
                  child: Row(
                    children: [
                      if (item.duration != null) ...[
                        const Icon(Icons.play_arrow_rounded, size: 13, color: Colors.white),
                        const SizedBox(width: 2),
                      ],
                      Flexible(
                        child: Text(formatBytes(item.bytes),
                            style: SiftText.mono(10.5, color: Colors.white), overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 2,
                right: 2,
                child: IgnorePointer(child: CheckDot(value: on, size: 18)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LockedCard extends StatelessWidget {
  const _LockedCard({required this.category, required this.busy, required this.onGrant});
  final CategoryResult category;
  final bool busy;
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    final info = category.kind.info;
    return SiftCard(
      borderColor: SiftColors.amber.withValues(alpha: 0.25),
      child: Row(
        children: [
          IconBubble(icon: info.icon, color: SiftColors.textDim),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(info.title, style: SiftText.title(15.5)),
                const SizedBox(height: 3),
                Text(category.note ?? 'Sift needs permission to look here.', style: SiftText.body(13)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          busy
              ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
              : SiftButton(label: 'Allow', height: 40, expand: false, ghost: true, onPressed: onGrant),
        ],
      ),
    );
  }
}

class _CleanBar extends StatelessWidget {
  const _CleanBar({required this.onClean});
  final VoidCallback onClean;

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final bytes = s.selectedBytes;
    final n = s.selected.length;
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
                    Text(n == 0 ? 'Nothing picked yet' : '${plural(n, 'item')} picked', style: SiftText.body(13)),
                  ],
                ),
              ),
              SiftButton(
                label: 'Clear',
                icon: Icons.auto_awesome_rounded,
                expand: false,
                onPressed: n == 0 ? null : onClean,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({required this.items});
  final List<JunkItem> items;

  @override
  Widget build(BuildContext context) {
    final byKind = <JunkKind, List<JunkItem>>{};
    for (final i in items) {
      byKind.putIfAbsent(i.kind, () => []).add(i);
    }
    final total = items.fold<int>(0, (a, b) => a + b.bytes);
    final hasMedia = items.any((i) => i.isMedia);
    final hasReview = byKind.keys.any((k) => k.info.safety == Safety.review);
    final demo = AppState.read(context).device.isDemo;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Clear ${formatBytes(total)}?', style: SiftText.hero(32)),
          const SizedBox(height: 6),
          Text('${plural(items.length, 'item')} from ${plural(byKind.length, 'category', 'categories')}',
              style: SiftText.body(14.5)),
          const SizedBox(height: 18),
          for (final MapEntry(key: k, value: list) in byKind.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  IconBubble(icon: k.info.icon, color: k.info.color, size: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('${k.info.title} · ${list.length}',
                        style: SiftText.body(14.5, color: SiftColors.text)),
                  ),
                  Text(formatBytes(list.fold(0, (a, b) => a + b.bytes)), style: SiftText.mono(13.5)),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (demo)
            _Warn('Preview mode: nothing will actually be deleted.', SiftColors.sky)
          else ...[
            if (hasMedia)
              _Warn('Your phone will ask you to confirm deleting photos and videos.', SiftColors.sky),
            if (hasReview)
              _Warn('Some of these are personal files. Give them a quick look first.', SiftColors.amber),
            _Warn('Files are removed for good. Photos may go to Recently Deleted first.', SiftColors.textDim),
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
                  label: 'Clear now',
                  icon: Icons.auto_awesome_rounded,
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
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.info_outline_rounded, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: SiftText.body(13, color: color))),
          ],
        ),
      );
}
