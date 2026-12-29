import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';
import 'rest_timer.dart';

/// The workout time as a small round button in the header, in whole minutes
/// (owner, 2026-12-29). A tap opens the full clock with the pause button. The
/// truth is in the session document, so it is still right after the app was
/// closed.
class WorkoutClock extends ConsumerStatefulWidget {
  const WorkoutClock({super.key});

  static const size = 48.0;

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

  @override
  Widget build(BuildContext context) {
    final time = ref
        .watch(todaySessionProvider)
        ?.workoutTime(ref.watch(clockProvider)());
    if (time == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Tooltip(
      message: 'Workout time',
      child: Pressable(
        semanticLabel: 'Workout time, ${plural(time.inMinutes, 'minute')}',
        onTap: () => showWorkoutClock(context),
        child: Container(
          width: WorkoutClock.size,
          height: WorkoutClock.size,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.surfaceMuted,
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.55),
              width: 1.5,
            ),
          ),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${time.inMinutes}',
                    style: text.titleMedium?.copyWith(
                      height: 1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'min',
                    style: text.labelSmall?.copyWith(
                      height: 1.1,
                      color: AppColors.onSurfaceVariant,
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

/// The full workout clock over a grey background, with the pause button.
Future<void> showWorkoutClock(BuildContext context) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close workout time',
  barrierColor: AppColors.surfaceMuted.withValues(alpha: 0.88),
  transitionDuration: Motion.slow,
  transitionBuilder: (context, a, _, child) => FadeTransition(
    opacity: a,
    child: ScaleTransition(
      scale: Tween(
        begin: 0.85,
        end: 1.0,
      ).animate(CurvedAnimation(parent: a, curve: Motion.curve)),
      child: child,
    ),
  ),
  pageBuilder: (context, _, _) => const _ClockDialog(),
);

class _ClockDialog extends ConsumerStatefulWidget {
  const _ClockDialog();

  @override
  ConsumerState<_ClockDialog> createState() => _ClockDialogState();
}

class _ClockDialogState extends ConsumerState<_ClockDialog>
    with SingleTickerProviderStateMixin {
  /// Only asks for frames; the dot follows the workout time itself, so it is
  /// at the top exactly when the seconds change.
  late final _frames = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Motion.loops(context) ? _frames.repeat() : _frames.stop();
  }

  @override
  void dispose() {
    _tick.cancel();
    _frames.dispose();
    super.dispose();
  }

  void _pause(SessionInfo session) {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    HapticFeedback.mediumImpact();
    ref
        .read(sessionRepositoryProvider)
        .pauseSession(uid, session.id, ref.read(clockProvider)());
    // No "Rest over" in the middle of a prayer.
    ref.read(restTimerProvider.notifier).stop();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final session = ref.watch(todaySessionProvider);
    final clock = ref.watch(clockProvider);
    if (session == null || session.startedAt == null) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: AnimatedBuilder(
                animation: _frames,
                builder: (context, child) {
                  final time = session.workoutTime(clock())!;
                  return CustomPaint(
                    painter: _OrbitPainter(
                      Motion.loops(context)
                          ? time.inMilliseconds % 1000 / 1000
                          : 0,
                    ),
                    child: SizedBox.square(
                      dimension: 304,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Workout time',
                            style: text.titleSmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: 236,
                            child: FittedBox(
                              child: Text(
                                formatLongClock(time),
                                semanticsLabel:
                                    'Workout time ${formatClock(time)}',
                                style: text.displaySmall?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          child!,
                        ],
                      ),
                    ),
                  );
                },
                child: IconButton.filled(
                  onPressed: () => _pause(session),
                  tooltip: 'Pause workout',
                  iconSize: 32,
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(64),
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                  ),
                  icon: const Icon(Icons.pause_rounded),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A round dark face; a lime dot with a fading tail goes around once a second.
class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.turn);

  /// 0..1, from the top, clockwise.
  final double turn;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(center, radius, Paint()..color = AppColors.surface);
    final track = radius - 12;
    canvas.drawCircle(
      center,
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = AppColors.surfaceMuted,
    );
    final angle = turn * 2 * math.pi - math.pi / 2;
    const tail = math.pi * 0.6;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle - tail);
    final rect = Rect.fromCircle(center: Offset.zero, radius: track);
    canvas.drawArc(
      rect,
      0,
      tail,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..shader = SweepGradient(
          endAngle: tail,
          colors: [AppColors.primary.withValues(alpha: 0), AppColors.primary],
        ).createShader(rect),
    );
    canvas.restore();
    final dot = center + Offset(math.cos(angle), math.sin(angle)) * track;
    canvas.drawCircle(
      dot,
      13,
      Paint()..color = AppColors.primary.withValues(alpha: 0.25),
    );
    canvas.drawCircle(dot, 8, Paint()..color = AppColors.primary);
  }

  @override
  bool shouldRepaint(_OrbitPainter old) => old.turn != turn;
}
