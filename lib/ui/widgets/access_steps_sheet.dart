import 'package:flutter/material.dart';

import '../../services/storage_service.dart';
import '../../theme/sift_theme.dart';
import 'common.dart';
import 'sheet.dart';

/// Walks the user through granting a permission the OS can't prompt for (macOS Full Disk Access).
/// [open] opens the relevant system screen; [check] says whether access is now granted.
/// Resolves true once access is confirmed.
Future<bool> showAccessSteps(
  BuildContext context, {
  required List<String> steps,
  required Future<void> Function() open,
  required Future<bool> Function() check,
}) async {
  final ok = await showSiftSheet<bool>(
    context,
    (_) => _AccessSteps(steps: steps, open: open, check: check),
  );
  return ok ?? false;
}

class _AccessSteps extends StatefulWidget {
  const _AccessSteps({required this.steps, required this.open, required this.check});
  final List<String> steps;
  final Future<void> Function() open;
  final Future<bool> Function() check;

  @override
  State<_AccessSteps> createState() => _AccessStepsState();
}

class _AccessStepsState extends State<_AccessSteps> {
  late final AppLifecycleListener _life = AppLifecycleListener(onResume: _recheck);
  bool _opened = false;
  bool _checking = false;
  bool _stillMissing = false;
  String? _appPath;

  @override
  void initState() {
    super.initState();
    _life;
    StorageService.appPath().then((p) {
      if (mounted) setState(() => _appPath = p);
    });
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _recheck() async {
    if (!_opened || _checking) return;
    setState(() => _checking = true);
    final ok = await widget.check();
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _checking = false;
        _stillMissing = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const IconBubble(icon: Icons.lock_open_rounded, color: SiftColors.lime, size: 52),
          const SizedBox(height: 16),
          Text('Turn on Full Disk Access', style: SiftText.hero(28)),
          const SizedBox(height: 6),
          Text(
            'Sift only reads names and sizes, and never deletes anything you didn\'t pick.',
            style: SiftText.body(14),
          ),
          const SizedBox(height: 18),
          for (final (i, s) in widget.steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: SiftColors.lime.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Text('${i + 1}', style: SiftText.mono(12, color: SiftColors.lime)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(s, style: SiftText.body(14, color: SiftColors.text))),
                ],
              ),
            ),
          if (_appPath != null) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: SiftColors.ink,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: SiftColors.stroke),
              ),
              child: SelectableText(_appPath!, style: SiftText.mono(11.5, color: SiftColors.textDim)),
            ),
          ],
          if (_stillMissing) ...[
            const SizedBox(height: 12),
            Text(
              'Sift still can\'t see the Trash. Check that the switch is on. If it is, quit and reopen Sift.',
              style: SiftText.body(13, color: SiftColors.amber),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: SiftButton(
                  label: _opened ? 'Open again' : 'Not now',
                  ghost: true,
                  onPressed: _opened ? widget.open : () => Navigator.pop(context, false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _checking
                    ? const Center(child: CircularProgressIndicator())
                    : SiftButton(
                        label: _opened ? 'I turned it on' : 'Open Settings',
                        icon: _opened ? Icons.check_rounded : Icons.open_in_new_rounded,
                        onPressed: () async {
                          if (!_opened) {
                            setState(() => _opened = true);
                            await widget.open();
                          } else {
                            await _recheck();
                          }
                        },
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
