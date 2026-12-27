import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/format.dart';
import '../../src/rust/api/model.dart' as core;

/// Volume per week as bars that grow in one after another. Tap a bar for its
/// week; the running week is lime, earlier ones dimmer.
class WeekBars extends StatefulWidget {
  const WeekBars({super.key, required this.weeks});

  /// Oldest first; the last [shown] are drawn.
  final List<core.WeekSummary> weeks;
  static const shown = 10;

  @override
  State<WeekBars> createState() => _WeekBarsState();
}

class _WeekBarsState extends State<WeekBars> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final all = widget.weeks;
    final weeks = all.sublist(math.max(0, all.length - WeekBars.shown));
    if (weeks.isEmpty) return const SizedBox.shrink();
    final i = (_picked ?? weeks.length - 1).clamp(0, weeks.length - 1);
    final week = weeks[i];
    final top = weeks.map((w) => w.volumeKg).reduce(math.max);
    final monday = parseIsoDate(week.weekStart);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${formatNumber(week.volumeKg.round())} kg',
          style: text.headlineMedium,
        ),
        Text(
          'Week of ${formatDayMonth(monday)} · '
          '${plural(week.sessionCount, 'workout')}',
          style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 104 * 1.12 + 6 + MediaQuery.textScalerOf(context).scale(20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (n, w) in weeks.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    label:
                        'Week of ${w.weekStart}: '
                        '${formatNumber(w.volumeKg.round())} kg',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _picked = n);
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0,
                              end: top == 0 ? 0 : w.volumeKg / top,
                            ),
                            duration: Motion.reduced(context)
                                ? Duration.zero
                                : Duration(milliseconds: 500 + 70 * n),
                            curve: Curves.easeOutBack,
                            builder: (context, v, _) => AnimatedContainer(
                              duration: Motion.normal,
                              height: math.max(3, 104 * v),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              constraints: const BoxConstraints(maxWidth: 24),
                              decoration: BoxDecoration(
                                color: n == i
                                    ? AppColors.primary
                                    : AppColors.chart[3],
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${parseIsoDate(w.weekStart).day}',
                            style: text.labelSmall?.copyWith(
                              color: n == i
                                  ? AppColors.onSurface
                                  : AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The last weeks as a grid of days (columns = weeks, Monday on top), filled
/// by how many sets were done.
class DayGrid extends StatelessWidget {
  const DayGrid({
    super.key,
    required this.today,
    required this.setsPerDay,
    this.weeks = 16,
  });

  final DateTime today;

  /// `YYYY-MM-DD` → sets; 0 = a workout without sets (treadmill).
  final Map<String, int> setsPerDay;
  final int weeks;

  static Color _color(int? sets) => switch (sets) {
    null => AppColors.border,
    < 8 => AppColors.chart[3],
    < 15 => AppColors.chart[1],
    _ => AppColors.chart[0],
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final small = text.labelSmall?.copyWith(color: AppColors.onSurfaceVariant);
    final monday = mondayOf(today);
    DateTime day(int week, int d) => DateTime(
      monday.year,
      monday.month,
      monday.day - 7 * (weeks - 1 - week) + d,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final cell = box.maxWidth / weeks;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 18,
                  child: Stack(
                    children: [
                      for (var w = 0; w < weeks; w++)
                        if (w == 0 && day(0, 0).day <= 14 ||
                            w > 0 && day(w, 0).month != day(w - 1, 0).month)
                          Positioned(
                            left: w * cell,
                            child: Text(
                              monthShort(day(w, 0).month),
                              style: small,
                            ),
                          ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    for (var w = 0; w < weeks; w++)
                      Column(
                        children: [
                          for (var d = 0; d < 7; d++)
                            Builder(
                              builder: (context) {
                                final date = day(w, d);
                                if (date.isAfter(today)) {
                                  return SizedBox.square(dimension: cell);
                                }
                                final sets = setsPerDay[formatIsoDate(date)];
                                return Tooltip(
                                  triggerMode: TooltipTriggerMode.tap,
                                  message:
                                      '${formatShortDate(date)}: '
                                      '${sets == null
                                          ? 'rest'
                                          : sets == 0
                                          ? 'treadmill'
                                          : plural(sets, 'set')}',
                                  child: Container(
                                    width: cell - 3,
                                    height: cell - 3,
                                    margin: const EdgeInsets.all(1.5),
                                    decoration: BoxDecoration(
                                      color: _color(sets),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                  ],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Text('Rest', style: small),
            const SizedBox(width: 6),
            for (final n in const [null, 1, 10, 20])
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  color: _color(n),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            const SizedBox(width: 3),
            Text('15+ sets', style: small),
          ],
        ),
      ],
    );
  }
}

/// A badge medal: filled lime with a shine when unlocked, otherwise a ring
/// that shows the progress.
class Medal extends StatelessWidget {
  const Medal({super.key, required this.badge, this.size = 64});

  final core.Badge badge;
  final double size;

  static IconData icon(String family) => switch (family) {
    'sessions' => Icons.fitness_center_rounded,
    'streak' => Icons.local_fire_department_rounded,
    'records' => Icons.emoji_events_rounded,
    'volume' => Icons.landscape_rounded,
    _ => Icons.explore_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final on = badge.unlockedOn != null;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: on ? 1 : badge.progress / badge.target),
      duration: Motion.reduced(context) ? Duration.zero : Motion.slow * 2,
      curve: Motion.curve,
      builder: (context, v, child) =>
          CustomPaint(painter: _MedalPainter(v, on), child: child),
      child: SizedBox.square(
        dimension: size,
        child: Icon(
          icon(badge.family),
          size: size * 0.42,
          color: on ? AppColors.onPrimary : AppColors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _MedalPainter extends CustomPainter {
  _MedalPainter(this.value, this.unlocked);

  final double value;
  final bool unlocked;

  /// Soft eight-sided cookie shape.
  static Path _shape(Size size, double inset) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - inset;
    final path = Path();
    for (var i = 0; i <= 96; i++) {
      final a = i / 96 * 2 * math.pi - math.pi / 2;
      final p =
          c + Offset.fromDirection(a, r * (0.95 + 0.05 * math.cos(8 * a)));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _shape(size, 3);
    if (unlocked) {
      canvas
        ..drawPath(
          shape,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFE6FF80), AppColors.primary, Color(0xFFA3CC00)],
            ).createShader(Offset.zero & size),
        )
        ..save()
        ..clipPath(shape)
        // A shine that crosses once.
        ..drawRect(
          Rect.fromLTWH(
            size.width * (value * 2.4 - 0.9),
            0,
            size.width * 0.25,
            size.height,
          ),
          Paint()..color = Colors.white.withValues(alpha: 0.35),
        )
        ..restore();
      return;
    }
    canvas.drawPath(shape, Paint()..color = AppColors.border);
    final metric = shape.computeMetrics().first;
    if (value > 0) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * value),
        Paint()
          ..color = AppColors.primaryDim
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_MedalPainter old) =>
      old.value != value || old.unlocked != unlocked;
}
