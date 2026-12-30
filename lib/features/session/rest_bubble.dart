import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import 'rest_timer.dart';

/// The running rest on every page outside the session (owner, 2026-12-29): a
/// lime circle above the navigation, red with the overtime once the rest is
/// over. A tap returns to the workout. Used as `floatingActionButton`.
class RestBubble extends ConsumerStatefulWidget {
  const RestBubble({super.key});

  static const size = 76.0;

  @override
  ConsumerState<RestBubble> createState() => _RestBubbleState();
}

class _RestBubbleState extends ConsumerState<RestBubble> {
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rest = ref.watch(restTimerProvider);
    final session = ref.watch(todaySessionProvider);
    final now = ref.watch(clockProvider)();
    final shown =
        rest != null &&
        session != null &&
        !session.isFinished &&
        !session.isPaused &&
        rest.overtime(now) < RestState.maxOvertime;
    if (shown) {
      _ticker ??= Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => setState(() {}),
      );
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
    return AnimatedSwitcher(
      duration: Motion.slow,
      switchInCurve: Motion.springy,
      switchOutCurve: Motion.curve,
      transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
      child: shown ? _Bubble(rest: rest, now: now) : const SizedBox.shrink(),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.rest, required this.now});

  final RestState rest;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final over = rest.remaining(now) == Duration.zero;
    final ink = over ? Colors.white : AppColors.onPrimary;
    final fill = over ? const Color(0xFFC9241B) : AppColors.primary;
    final left = rest.totalSeconds == 0
        ? 0.0
        : rest.remaining(now).inMilliseconds / (rest.totalSeconds * 1000);
    return Pressable(
      semanticLabel: over
          ? 'Rest over, ${rest.clock(now)}. Back to the workout'
          : 'Resting, ${rest.clock(now)} left. Back to the workout',
      onTap: () => context.push(Routes.session),
      child: AnimatedContainer(
        duration: Motion.normal,
        width: RestBubble.size,
        height: RestBubble.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: fill,
          boxShadow: [
            BoxShadow(color: fill.withValues(alpha: 0.35), blurRadius: 24),
          ],
        ),
        child: CustomPaint(
          painter: _LeftPainter(over ? 1 : left.clamp(0, 1), ink),
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'REST',
                      style: text.labelSmall?.copyWith(
                        color: ink,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      rest.clock(now),
                      style: text.titleMedium?.copyWith(
                        color: ink,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ring with the time left, just inside the edge.
class _LeftPainter extends CustomPainter {
  _LeftPainter(this.left, this.color);

  final double left;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final arc = (Offset.zero & size).deflate(6);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5;
    canvas.drawArc(
      arc,
      0,
      math.pi * 2,
      false,
      pen..color = color.withValues(alpha: 0.18),
    );
    if (left <= 0) return;
    canvas.drawArc(
      arc,
      -math.pi / 2,
      math.pi * 2 * left,
      false,
      pen..color = color,
    );
  }

  @override
  bool shouldRepaint(_LeftPainter old) =>
      old.left != left || old.color != color;
}
