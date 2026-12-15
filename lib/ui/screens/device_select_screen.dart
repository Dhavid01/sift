import 'package:flutter/material.dart';

import '../../brand/device_glyph.dart';
import '../../brand/sift_logo.dart';
import '../../models/device.dart';
import '../../state/app_state.dart';
import '../../theme/sift_theme.dart';
import '../widgets/ambient_background.dart';
import '../widgets/common.dart';
import 'home_screen.dart';

class DeviceSelectScreen extends StatefulWidget {
  const DeviceSelectScreen({super.key, this.fromHome = false});

  final bool fromHome;

  @override
  State<DeviceSelectScreen> createState() => _DeviceSelectScreenState();
}

class _DeviceSelectScreenState extends State<DeviceSelectScreen> {
  DeviceKind? _picked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppState.read(context);
    _picked ??= s.chosen ?? s.device.kind;
  }

  Future<void> _continue() async {
    final s = AppState.read(context);
    await s.choose(_picked!);
    if (!mounted) return;
    if (widget.fromHome) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(siftRoute(const HomeScreen()));
    }
  }

  void _locked(DeviceKind k) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Sift cleans the device it runs on. Install Sift on your ${k.label} to tidy it up.'),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final cards = [
      for (final k in DeviceKind.values)
        _DeviceCard(
          kind: k,
          available: s.canChoose(k),
          selected: _picked == k,
          isThisDevice: s.device.kind == k,
          subtitle: s.device.kind == k ? s.device.model : null,
          onTap: () => s.canChoose(k) ? setState(() => _picked = k) : _locked(k),
          wide: wide,
        ),
    ];

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: ContentWidth(
            max: 980,
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (widget.fromHome) ...[
                        RoundIconButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.pop(context)),
                        const SizedBox(width: 14),
                      ],
                      const SiftWordmark(height: 22),
                    ],
                  ),
                  const Spacer(flex: 2),
                  const Eyebrow('Step 1 · Choose a device', color: SiftColors.lime),
                  const SizedBox(height: 14),
                  Text('Which device are\nwe tidying today?', style: SiftText.hero(wide ? 52 : 38)),
                  const SizedBox(height: 14),
                  Text(
                    s.device.isDemo
                        ? 'You\'re in preview mode. Pick any device to see how Sift works with simulated junk.'
                        : 'Sift cleans the device it\'s running on. Install it on your other devices to clean them too.',
                    style: SiftText.body(15.5),
                  ),
                  const Spacer(),
                  if (wide)
                    SizedBox(
                      height: 300,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < cards.length; i++) ...[
                            if (i > 0) const SizedBox(width: 16),
                            Expanded(child: cards[i]),
                          ],
                        ],
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (var i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(height: 12),
                          cards[i],
                        ],
                      ],
                    ),
                  const Spacer(flex: 2),
                  SiftButton(
                    label: _picked == null ? 'Pick a device' : 'Continue with ${_picked!.label}',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: _picked == null ? null : _continue,
                  ),
                ],
              ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.kind,
    required this.available,
    required this.selected,
    required this.isThisDevice,
    required this.onTap,
    required this.wide,
    this.subtitle,
  });

  final DeviceKind kind;
  final bool available;
  final bool selected;
  final bool isThisDevice;
  final String? subtitle;
  final VoidCallback onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (available)
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(color: SiftColors.lime, shape: BoxShape.circle),
          )
        else
          const Icon(Icons.lock_rounded, size: 13, color: SiftColors.textFaint),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            isThisDevice ? 'This device' : (available ? 'Preview' : 'Not this device'),
            style: SiftText.body(12.5, color: available ? SiftColors.lime : SiftColors.textFaint),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    final glyph = TweenAnimationBuilder<double>(
      tween: Tween(end: selected ? 1 : 0),
      duration: const Duration(milliseconds: 350),
      builder: (_, g, _) => DeviceGlyph(
        kind: kind,
        size: wide ? 96 : 58,
        glow: g,
        color: available ? SiftColors.text : SiftColors.textFaint,
      ),
    );

    final text = Column(
      crossAxisAlignment: wide ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(kind.label, style: SiftText.title(19, color: available ? SiftColors.text : SiftColors.textDim)),
        const SizedBox(height: 4),
        if (subtitle != null)
          Text(subtitle!, style: SiftText.body(13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 6),
        status,
      ],
    );

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: available ? 1 : 0.55,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          boxShadow: selected
              ? [BoxShadow(color: SiftColors.lime.withValues(alpha: 0.16), blurRadius: 40, spreadRadius: -4)]
              : null,
        ),
        child: SiftCard(
          onTap: onTap,
          radius: 26,
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: wide ? 26 : 16),
          borderColor: selected ? SiftColors.lime.withValues(alpha: 0.8) : SiftColors.stroke,
          color: selected ? SiftColors.surfaceHi.withValues(alpha: 0.9) : null,
          child: wide
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [glyph, const SizedBox(height: 22), text],
                )
              : Row(
                  children: [
                    glyph,
                    const SizedBox(width: 16),
                    Expanded(child: text),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: selected
                          ? const Icon(Icons.check_circle_rounded, color: SiftColors.lime, key: ValueKey(1))
                          : Icon(
                              available ? Icons.circle_outlined : Icons.lock_outline_rounded,
                              color: SiftColors.textFaint,
                              key: const ValueKey(0),
                            ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
