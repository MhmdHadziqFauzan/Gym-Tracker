import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';

/// The workout time at the very top of a session (owner, 2026-12-29). It
/// starts with "Start workout" and can be paused. The truth is in the session
/// document, so it is still right after the app was closed.
class WorkoutClock extends ConsumerStatefulWidget {
  const WorkoutClock({super.key});

  @override
  ConsumerState<WorkoutClock> createState() => _WorkoutClockState();
}

class _WorkoutClockState extends ConsumerState<WorkoutClock> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  void _toggle(SessionInfo session) {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    HapticFeedback.mediumImpact();
    final now = ref.read(clockProvider)();
    final repo = ref.read(sessionRepositoryProvider);
    session.isPaused
        ? repo.resumeSession(
            uid,
            session.id,
            pausedSeconds: session.pausedSecondsAt(now),
          )
        : repo.pauseSession(uid, session.id, now);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(todaySessionProvider);
    final time = session?.workoutTime(ref.watch(clockProvider)());
    if (session == null || time == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final paused = session.isPaused;
    final clock = formatClock(time);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: AnimatedContainer(
        duration: Motion.normal,
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: paused
                ? AppColors.surfaceMuted
                : AppColors.primary.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.timer_outlined,
              size: 20,
              color: paused ? AppColors.onSurfaceVariant : AppColors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                paused ? 'Paused' : 'Workout time',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
            Text(
              clock,
              semanticsLabel: 'Workout time $clock',
              style: text.titleLarge?.copyWith(
                color: paused ? AppColors.onSurfaceVariant : null,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filled(
              onPressed: () => _toggle(session),
              tooltip: paused ? 'Resume workout time' : 'Pause workout time',
              style: IconButton.styleFrom(
                backgroundColor: paused
                    ? AppColors.primary
                    : AppColors.surfaceMuted,
                foregroundColor: paused
                    ? AppColors.onPrimary
                    : AppColors.onSurface,
              ),
              icon: AnimatedSwitcher(
                duration: Motion.normal,
                transitionBuilder: (child, a) =>
                    ScaleTransition(scale: a, child: child),
                child: Icon(
                  paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  key: ValueKey(paused),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
