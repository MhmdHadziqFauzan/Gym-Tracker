import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/rest_alerts.dart';
import '../nutrition/fuel_card.dart';
import 'rest_timer.dart';

/// Full-screen rest: lime liquid drains with the time left, readable from
/// the bench. Opens by itself when a rest starts (owner, 2026-12-28).
/// "Minimize", a swipe or back returns to the sets; the rest keeps running
/// in the banner. Completes when it is closed.
Future<void> showRestFocus(BuildContext context) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close timer',
  transitionDuration: Motion.slow,
  transitionBuilder: (context, a, _, child) => SlideTransition(
    position: Tween(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: a, curve: Motion.emphasized)),
    child: child,
  ),
  pageBuilder: (context, _, _) => const _RestFocus(),
);

class _RestFocus extends ConsumerStatefulWidget {
  const _RestFocus();

  @override
  ConsumerState<_RestFocus> createState() => _RestFocusState();
}

class _RestFocusState extends ConsumerState<_RestFocus>
    with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );
  late final Timer _tick;
  bool _closing = false;
  int _lastSecond = -1;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => setState(() {}),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Motion.loops(context) ? _wave.repeat() : _wave.stop();
  }

  @override
  void dispose() {
    _tick.cancel();
    _wave.dispose();
    super.dispose();
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = ref.watch(restTimerProvider);
    final left = state?.remaining(ref.watch(clockProvider)()) ?? Duration.zero;
    // Over or skipped: back to the sets, where the banner says so.
    if (left == Duration.zero) _close();
    final seconds = (left.inMilliseconds / 1000).ceil();
    if (seconds != _lastSecond) {
      if (seconds <= 3 && seconds > 0) HapticFeedback.mediumImpact();
      _lastSecond = seconds;
    }
    final level = state == null
        ? 0.0
        : left.inMilliseconds / (state.totalSeconds * 1000);
    final timer = ref.read(restTimerProvider.notifier);
    return GestureDetector(
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0).abs() > 300) _close();
      },
      child: Scaffold(
        body: CustomPaint(
          painter: WavePainter(
            level: level.clamp(0, 1),
            time: _wave,
            // Deep lime: the white time stays readable above and below it.
            color: const Color(0xFF55700A),
            strength: 2.2,
          ),
          child: SafeArea(
            child: SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: FilledButton.icon(
                        onPressed: _close,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.surfaceMuted,
                          foregroundColor: AppColors.onSurface,
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        icon: const Icon(
                          Icons.close_fullscreen_rounded,
                          size: 18,
                        ),
                        label: const Text('Minimize'),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text('Rest', style: text.titleLarge),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: FittedBox(
                      child: Text(
                        '${seconds ~/ 60}:'
                        '${(seconds % 60).toString().padLeft(2, '0')}',
                        style: text.displayLarge?.copyWith(
                          fontSize: 132,
                          height: 1.05,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      'Next: ${state?.next ?? ''}',
                      textAlign: TextAlign.center,
                      style: text.titleMedium,
                    ),
                  ),
                  const Spacer(flex: 2),
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: () => timer.addSeconds(restAddSeconds),
                            child: const Text('+30 s'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              timer.stop();
                              _close();
                            },
                            child: const Text('Skip rest'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
