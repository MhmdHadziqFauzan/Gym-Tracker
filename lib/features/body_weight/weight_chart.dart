import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/body_weight.dart';
import '../../domain/format.dart';

/// Weight over time (owner, 2026-12-24: "track atau grafik di menu berat").
///
/// One series, so no legend: a 2px lime line with a 10% wash, 8px+ dots with
/// a surface ring, the latest value at the line's end, recessive hairline
/// grid. Dates sit on a time axis (weekly weigh-ins stay evenly apart).
/// Tap or drag: a crosshair snaps to the nearest weigh-in and a tooltip
/// shows its date and weight. The entry list under the chart is its table.
class WeightChart extends StatefulWidget {
  const WeightChart({
    super.key,
    required this.entries,
    this.height = 210,
    this.label = 'Body weight chart',
  });

  /// Read by screen readers. Also used for the strength of an exercise.
  final String label;

  /// Any order; one per date.
  final List<BodyWeightEntry> entries;
  final double height;

  @override
  State<WeightChart> createState() => _WeightChartState();
}

enum _Range {
  month('1M', 31),
  quarter('3M', 92),
  all('All', null);

  const _Range(this.label, this.days);
  final String label;
  final int? days;
}

class _WeightChartState extends State<WeightChart>
    with SingleTickerProviderStateMixin {
  /// Draws the line from left to right when it appears.
  late final _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _draw.value = 1;
    } else if (_draw.isDismissed) {
      _draw.forward();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  _Range _range = _Range.all;
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final all = [...widget.entries]..sort((a, b) => a.date.compareTo(b.date));
    if (all.isEmpty) return const SizedBox.shrink();
    final last = parseIsoDate(all.last.date);
    final span = last.difference(parseIsoDate(all.first.date)).inDays;
    final days = _range.days;
    final points = days == null
        ? all
        : [
            for (final e in all)
              if (last.difference(parseIsoDate(e.date)).inDays < days) e,
          ];
    final selected = _selected != null && _selected! < points.length
        ? _selected
        : null;
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Ranges only once the data is longer than the shortest one.
        if (span > _Range.month.days!) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final r in _Range.values)
                ChoiceChip(
                  label: Text(r.label),
                  selected: r == _range,
                  onSelected: (_) => setState(() {
                    _range = r;
                    _selected = null;
                    if (!Motion.reduced(context)) _draw.forward(from: 0);
                  }),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Semantics(
          label:
              '${widget.label}: '
              '${points.map((e) => '${_axisDate(e.date)}: ${formatKg(e.weightKg)}').join(', ')}',
          excludeSemantics: true,
          child: LayoutBuilder(
            builder: (context, box) {
              final layout = _Layout(points, Size(box.maxWidth, widget.height));
              void pick(Offset at) {
                final i = layout.nearest(at.dx);
                if (i != _selected) HapticFeedback.selectionClick();
                setState(() => _selected = i);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => pick(d.localPosition),
                onHorizontalDragStart: (d) => pick(d.localPosition),
                onHorizontalDragUpdate: (d) => pick(d.localPosition),
                child: CustomPaint(
                  size: Size(box.maxWidth, widget.height),
                  painter: _ChartPainter(
                    layout: layout,
                    draw: _draw,
                    selected: selected,
                    textStyle: text.labelSmall!,
                    valueStyle: text.labelLarge!,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// `Dec 4`.
String _axisDate(String iso) {
  final d = parseIsoDate(iso);
  return formatShortDate(d).split(', ').last;
}

/// Plot geometry: where each weigh-in lands and the y ticks.
class _Layout {
  _Layout(this.points, this.size) {
    final weights = [for (final p in points) p.weightKg];
    final lo = weights.reduce(math.min), hi = weights.reduce(math.max);
    final range = math.max(hi - lo, 2.0);
    step = _niceStep(range / 3);
    minY = ((lo - range * 0.15) / step).floorToDouble() * step;
    maxY = ((hi + range * 0.15) / step).ceilToDouble() * step;
    final first = parseIsoDate(points.first.date);
    final days = [
      for (final p in points)
        parseIsoDate(p.date).difference(first).inDays.toDouble(),
    ];
    final lastDay = days.last;
    xs = [
      for (final d in days)
        lastDay == 0
            ? (plot.left + plot.right) / 2
            : plot.left + d / lastDay * plot.width,
    ];
    ys = [for (final w in weights) y(w)];
  }

  final List<BodyWeightEntry> points;
  final Size size;
  late final double step, minY, maxY;
  late final List<double> xs, ys;

  static const _left = 40.0, _top = 30.0, _bottom = 26.0, _right = 14.0;

  Rect get plot =>
      Rect.fromLTRB(_left, _top, size.width - _right, size.height - _bottom);

  double y(double kg) =>
      plot.bottom - (kg - minY) / (maxY - minY) * plot.height;

  List<double> get ticks => [
    for (var v = minY; v <= maxY + step / 2; v += step) v,
  ];

  int nearest(double x) {
    var best = 0;
    for (var i = 1; i < xs.length; i++) {
      if ((xs[i] - x).abs() < (xs[best] - x).abs()) best = i;
    }
    return best;
  }

  static double _niceStep(double raw) {
    for (final s in const [0.5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0]) {
      if (s >= raw) return s;
    }
    return 100;
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.layout,
    required this.draw,
    required this.selected,
    required this.textStyle,
    required this.valueStyle,
  }) : super(repaint: draw);

  final Animation<double> draw;

  final _Layout layout;
  final int? selected;
  final TextStyle textStyle;
  final TextStyle valueStyle;

  static const _line = AppColors.primary;
  static const _ring = AppColors.surfaceAlt; // the card the chart sits on

  @override
  void paint(Canvas canvas, Size size) {
    final plot = layout.plot;
    final axisText = textStyle.copyWith(color: AppColors.onSurfaceVariant);

    // Grid and y labels: hairline, solid, recessive.
    final grid = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (final v in layout.ticks) {
      final y = layout.y(v);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      _text(
        canvas,
        formatNumber(v, maxDecimals: 1),
        axisText,
        Offset(plot.left - 8, y),
        align: Alignment.centerRight,
      );
    }

    // X labels: the latest weigh-in always, then earlier ones from the left
    // wherever a label fits without touching its neighbours (the x axis is
    // time-proportional, so two close dates would otherwise overlap).
    final xs = layout.xs, ys = layout.ys, points = layout.points;
    const labelGap = 72.0;
    final last = points.length - 1;
    final labelled = <int>{last};
    double? previous;
    for (var i = 0; i < last; i++) {
      final fitsLeft = previous == null || xs[i] - previous >= labelGap;
      if (fitsLeft && xs[last] - xs[i] >= labelGap) {
        labelled.add(i);
        previous = xs[i];
      }
    }
    for (final i in labelled) {
      _text(
        canvas,
        _axisDate(points[i].date),
        axisText,
        Offset(xs[i], plot.bottom + 8),
        align: points.length == 1
            ? Alignment.topCenter
            : i == 0
            ? Alignment.topLeft
            : i == points.length - 1
            ? Alignment.topRight
            : Alignment.topCenter,
        nudge: true,
      );
    }

    // Area wash and line.
    final t = Motion.emphasized.transform(draw.value);
    if (points.length > 1) {
      canvas.save();
      if (t < 1) {
        canvas.clipRect(
          Rect.fromLTRB(0, 0, plot.left + plot.width * t, size.height),
        );
      }
      final line = Path()..moveTo(xs.first, ys.first);
      for (var i = 1; i < xs.length; i++) {
        line.lineTo(xs[i], ys[i]);
      }
      final area = Path.from(line)
        ..lineTo(xs.last, plot.bottom)
        ..lineTo(xs.first, plot.bottom)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _line.withValues(alpha: 0.12),
              _line.withValues(alpha: 0.0),
            ],
          ).createShader(plot),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = _line
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    }

    // Crosshair under the dots.
    final sel = selected;
    if (sel != null) {
      canvas.drawLine(
        Offset(xs[sel], plot.top - 6),
        Offset(xs[sel], plot.bottom),
        Paint()
          ..color = AppColors.onSurfaceVariant.withValues(alpha: 0.7)
          ..strokeWidth = 1,
      );
    }

    // Dots with a 2px surface ring.
    for (var i = 0; i < xs.length; i++) {
      if (points.length > 1 && xs[i] > plot.left + plot.width * t + 1) break;
      final r = i == sel ? 6.0 : 4.5;
      final c = Offset(xs[i], ys[i]);
      canvas.drawCircle(c, r + 2, Paint()..color = _ring);
      canvas.drawCircle(c, r, Paint()..color = _line);
    }

    if (sel != null) {
      _tooltip(canvas, size, sel);
    } else if (t > 0.98) {
      // The latest value at the line's end.
      _text(
        canvas,
        formatKg(points.last.weightKg),
        valueStyle.copyWith(
          color: AppColors.onSurface,
          fontWeight: FontWeight.w800,
        ),
        Offset(xs.last, ys.last - 12),
        align: Alignment.bottomCenter,
        nudge: true,
      );
    }
  }

  void _tooltip(Canvas canvas, Size size, int i) {
    final p = layout.points[i];
    final title = TextPainter(
      text: TextSpan(
        text: formatShortDate(parseIsoDate(p.date)),
        style: textStyle.copyWith(color: AppColors.onSurfaceVariant),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final value = TextPainter(
      text: TextSpan(
        text: formatKg(p.weightKg),
        style: valueStyle.copyWith(
          color: AppColors.onSurface,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    const pad = 8.0;
    final w = math.max(title.width, value.width) + pad * 2;
    final h = title.height + value.height + pad * 2;
    final x = (layout.xs[i] - w / 2).clamp(0.0, size.width - w);
    // Above the dot, or below it when there is no room: never on it.
    final above = layout.ys[i] - 14 - h;
    final y = above >= 0 ? above : layout.ys[i] + 14;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, w, h),
      const Radius.circular(10),
    );
    canvas.drawRRect(rect, Paint()..color = AppColors.surfaceMuted);
    title.paint(canvas, Offset(x + pad, y + pad));
    value.paint(canvas, Offset(x + pad, y + pad + title.height));
  }

  /// Draws [s] anchored at [at] by [align]; [nudge] keeps it on the canvas.
  void _text(
    Canvas canvas,
    String s,
    TextStyle style,
    Offset at, {
    Alignment align = Alignment.center,
    bool nudge = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = at.dx - tp.width * (align.x + 1) / 2;
    final dy = at.dy - tp.height * (align.y + 1) / 2;
    if (nudge) dx = dx.clamp(0.0, layout.size.width - tp.width);
    tp.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.layout.points != layout.points ||
      old.layout.size != layout.size ||
      old.selected != selected;
}
