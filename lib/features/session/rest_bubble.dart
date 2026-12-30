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

  static const size = 60.0;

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
            BoxShadow(color: fill.withValues(alpha: 0.35), blurRadius: 18),
          ],
        ),
        child: CustomPaint(
          painter: _RestRingPainter(
            left: over ? 1 : left.clamp(0, 1),
            color: ink,
            label: text.labelSmall!.copyWith(
              color: ink,
              fontSize: 9,
              height: 1,
              letterSpacing: 0,
              fontWeight: FontWeight.w900,
            ),
          ),
          child: ExcludeSemantics(
            child: Padding(
              // Inside the ring; a little lower, clear of the word.
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 11),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  rest.clock(now),
                  style: text.titleSmall?.copyWith(
                    color: ink,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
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

/// Ring with the time left, just inside the edge. "REST" is part of the line
/// at the top, like ──REST── (owner, 2026-12-30).
class _RestRingPainter extends CustomPainter {
  _RestRingPainter({
    required this.left,
    required this.color,
    required this.label,
  });

  final double left;
  final Color color;
  final TextStyle label;

  static const _stroke = 3.0;
  static const _inset = 7.5;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - _inset;
    final letters = [
      for (final c in 'REST'.split(''))
        TextPainter(
          text: TextSpan(text: c, style: label),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];
    const spacing = 0.6;
    final width = letters.fold(0.0, (w, l) => w + l.width + spacing) - spacing;

    // Each letter stands on the circle, turned with it.
    var x = -width / 2;
    for (final letter in letters) {
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate((x + letter.width / 2) / radius);
      letter.paint(
        canvas,
        Offset(-letter.width / 2, -radius - letter.height / 2),
      );
      canvas.restore();
      x += letter.width + spacing;
      letter.dispose();
    }

    // The line runs from the end of the word around to its start.
    final gap = (width / 2 + 2 + _stroke / 2) / radius;
    final arc = Rect.fromCircle(center: center, radius: radius);
    final sweep = math.pi * 2 - gap * 2;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _stroke;
    final start = -math.pi / 2 + gap;
    canvas.drawArc(
      arc,
      start,
      sweep,
      false,
      pen..color = color.withValues(alpha: 0.18),
    );
    if (left <= 0) return;
    canvas.drawArc(arc, start, sweep * left, false, pen..color = color);
  }

  @override
  bool shouldRepaint(_RestRingPainter old) =>
      old.left != left || old.color != color || old.label != label;
}
