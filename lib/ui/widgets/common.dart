import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/sift_theme.dart';
import '../../utils/format.dart';

class SiftCard extends StatelessWidget {
  const SiftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 24,
    this.color,
    this.borderColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return Material(
      color: color ?? SiftColors.surface.withValues(alpha: 0.78),
      shape: RoundedRectangleBorder(
        borderRadius: br,
        side: BorderSide(color: borderColor ?? SiftColors.stroke),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: br,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// The primary pill button, with a soft lime glow and a press squish.
class SiftButton extends StatefulWidget {
  const SiftButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.ghost = false,
    this.expand = true,
    this.height = 58,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool ghost;
  final bool expand;
  final double height;

  @override
  State<SiftButton> createState() => _SiftButtonState();
}

class _SiftButtonState extends State<SiftButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final fg = widget.ghost ? SiftColors.text : SiftColors.ink;
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 20, color: fg),
          const SizedBox(width: 10),
        ],
        Text(widget.label, style: SiftText.title(16, color: fg)),
      ],
    );
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled ? 1 : 0.4,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 26),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.height),
              gradient: widget.ghost ? null : SiftColors.limeGradient,
              color: widget.ghost ? SiftColors.surfaceHi.withValues(alpha: 0.7) : null,
              border: widget.ghost ? Border.all(color: SiftColors.stroke) : null,
              boxShadow: widget.ghost || !enabled
                  ? null
                  : [
                      BoxShadow(
                        color: SiftColors.lime.withValues(alpha: 0.28),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Round checkbox. value: true, false, or null for "some".
class CheckDot extends StatelessWidget {
  const CheckDot({super.key, required this.value, this.size = 24, this.onTap});

  final bool? value;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = value != false;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: value == true ? SiftColors.lime : Colors.transparent,
            border: Border.all(
              color: on ? SiftColors.lime : SiftColors.textFaint,
              width: 1.8,
            ),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: value == true
                ? Icon(Icons.check_rounded, key: const ValueKey(1), size: size * 0.68, color: SiftColors.ink)
                : value == null
                    ? Center(
                        key: const ValueKey(2),
                        child: Container(
                          width: size * 0.42,
                          height: 2.4,
                          decoration: BoxDecoration(
                            color: SiftColors.lime,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey(0)),
          ),
        ),
      ),
    );
  }
}

/// Animated "12.4 GB" with the number in the display face and a quieter unit.
class BytesText extends StatelessWidget {
  const BytesText(
    this.bytes, {
    super.key,
    this.size = 40,
    this.color = SiftColors.text,
    this.unitColor,
    this.duration = const Duration(milliseconds: 900),
    this.mono = false,
  });

  final int bytes;
  final double size;
  final Color color;
  final Color? unitColor;
  final Duration duration;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: bytes.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (_, v, _) {
        final p = byteParts(v);
        final numStyle = mono ? SiftText.mono(size, color: color) : SiftText.hero(size, color: color);
        return Text.rich(
          TextSpan(children: [
            TextSpan(text: p.value, style: numStyle),
            TextSpan(
              text: ' ${p.unit}',
              style: (mono ? SiftText.mono(size * 0.55) : SiftText.title(size * 0.42))
                  .copyWith(color: unitColor ?? color.withValues(alpha: 0.6)),
            ),
          ]),
          maxLines: 1,
        );
      },
    );
  }
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: SiftText.eyebrow(color: color ?? SiftColors.textFaint));
}

class IconBubble extends StatelessWidget {
  const IconBubble({super.key, required this.icon, required this.color, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
          Text(text, style: SiftText.body(11.5, color: color, weight: FontWeight.w500).copyWith(height: 1.1)),
        ],
      ),
    );
  }
}

class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 0, this.blur = 22});
  final Widget child;
  final double radius;
  final double blur;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: child),
    );
  }
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.onTap, this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: SiftColors.surfaceHi.withValues(alpha: 0.75),
      shape: const CircleBorder(side: BorderSide(color: SiftColors.stroke)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20, color: SiftColors.text)),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

/// Centres content and caps its width on tablets and Macs.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.max = 720});
  final Widget child;
  final double max;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: child),
      );
}

Route<T> siftRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 520),
      reverseTransitionDuration: const Duration(milliseconds: 360),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: c,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(c),
            child: child,
          ),
        );
      },
    );
