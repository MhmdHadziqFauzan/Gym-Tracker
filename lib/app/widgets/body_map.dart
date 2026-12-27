import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../src/rust/api/model.dart' as core;
import '../theme.dart';
import 'exercise_motion.dart';

/// UI name of a muscle.
String muscleName(core.Muscle m) => switch (m) {
  core.Muscle.chest => 'Chest',
  core.Muscle.shoulders => 'Shoulders',
  core.Muscle.rearDelts => 'Rear delts',
  core.Muscle.biceps => 'Biceps',
  core.Muscle.triceps => 'Triceps',
  core.Muscle.forearms => 'Forearms',
  core.Muscle.lats => 'Lats',
  core.Muscle.upperBack => 'Upper back',
  core.Muscle.traps => 'Traps',
  core.Muscle.lowerBack => 'Lower back',
  core.Muscle.abs => 'Abs',
  core.Muscle.glutes => 'Glutes',
  core.Muscle.quads => 'Quads',
  core.Muscle.hamstrings => 'Hamstrings',
  core.Muscle.calves => 'Calves',
};

Path _svg(String d) => buildPath(d.replaceAll(RegExp('[^A-Z]'), ''), [
  for (final m in RegExp(r'-?\d+(\.\d+)?').allMatches(d))
    double.parse(m.group(0)!),
]);

/// The left half of the figure (viewer's side), 120 x 240, mirrored at x=60.
abstract final class _Shapes {
  static const _shoulder =
      'M40 44 Q29 44 26 56 Q25 64 28 68 Q34 62 40 54 Q42 48 40 44 Z';
  static const _upperArm =
      'M28 69 Q35 64 36 68 Q37 80 33 91 Q28 93 25 90 Q24 78 28 69 Z';
  static const _forearm =
      'M24 93 Q30 96 33 94 Q32 108 26 120 L21 119 Q19 104 24 93 Z';

  static const front = <(core.Muscle, String)>[
    (core.Muscle.traps, 'M58 36 L54 34 Q50 40 42 43 Q50 46 58 45 Z'),
    (core.Muscle.shoulders, _shoulder),
    (core.Muscle.chest, 'M59 48 Q48 45 42 50 Q38 58 37 64 Q44 74 59 70 Z'),
    (core.Muscle.biceps, _upperArm),
    (core.Muscle.forearms, _forearm),
    (core.Muscle.abs, 'M59 74 L52 74 Q50 78 51 83 L59 83 Z'),
    (core.Muscle.abs, 'M59 85 L51 85 Q50 90 51 94 L59 94 Z'),
    (core.Muscle.abs, 'M59 96 L51 96 Q50 101 51 106 L59 106 Z'),
    (core.Muscle.abs, 'M59 108 L51 108 Q53 117 59 122 Z'),
    (
      core.Muscle.abs,
      'M48 76 Q42 74 38 69 Q40 84 41 96 L40 108 Q44 112 49 112 Q47 94 48 76 Z',
    ),
    (
      core.Muscle.quads,
      'M40 114 Q34 130 36 152 Q38 166 43 172 Q50 172 54 166 Q58 146 58 126 '
          'Q50 118 40 114 Z',
    ),
    (
      core.Muscle.calves,
      'M41 183 Q36 194 40 212 L44 226 L51 226 Q55 206 53 184 Q47 188 41 183 Z',
    ),
  ];

  static const back = <(core.Muscle, String)>[
    (core.Muscle.traps, 'M59 32 L54 34 Q50 40 42 43 Q51 50 55 62 L59 76 Z'),
    (core.Muscle.rearDelts, _shoulder),
    (core.Muscle.upperBack, 'M42 47 Q40 55 42 62 Q50 71 57 73 Q53 58 42 47 Z'),
    (
      core.Muscle.lats,
      'M38 60 Q39 80 45 95 Q52 99 59 98 L59 78 Q46 74 40 63 Z',
    ),
    (core.Muscle.lowerBack, 'M59 101 Q52 102 46 98 Q45 107 46 111 L59 116 Z'),
    (core.Muscle.triceps, _upperArm),
    (core.Muscle.forearms, _forearm),
    (
      core.Muscle.glutes,
      'M59 119 Q46 111 40 116 Q35 128 39 138 Q50 144 59 136 Z',
    ),
    (
      core.Muscle.hamstrings,
      'M39 141 Q50 147 58 140 Q58 158 54 172 Q48 168 42 172 Q36 158 39 141 Z',
    ),
    (
      core.Muscle.calves,
      'M42 176 Q48 172 54 177 Q58 192 52 208 L50 226 L44 226 L42 210 '
          'Q36 194 42 176 Z',
    ),
  ];

  static final frontPaths = _build(front);
  static final backPaths = _build(back);

  static final _mirror = Matrix4.identity()
    ..translateByDouble(120, 0, 0, 1)
    ..scaleByDouble(-1, 1, 1, 1);

  static List<(core.Muscle, Path)> _build(
    List<(core.Muscle, String)> shapes,
  ) => [
    for (final (m, d) in shapes)
      (m, _svg(d)..addPath(_svg(d).transform(_mirror.storage), Offset.zero)),
  ];

  /// Head, neck, trunk, hands, knees and feet: never coloured.
  static final body = () {
    final half =
        _svg('M60 30 L54 34 Q50 40 41 43 Q36 56 38 70 Q41 92 39 116 L60 126 Z')
          ..addOval(const Rect.fromLTWH(17.5, 118, 8.5, 14))
          ..addOval(const Rect.fromLTWH(41, 170, 13, 14))
          ..addOval(const Rect.fromLTWH(38, 226, 15, 8));
    return Path()
      ..addPath(half, Offset.zero)
      ..addPath(half.transform(_mirror.storage), Offset.zero)
      ..addOval(const Rect.fromLTWH(50, 6, 20, 25));
  }();
}

/// Front and back of a body; every muscle gets its own colour. The colours
/// wash in from head to toe, and muscles in [pulsing] breathe softly.
class BodyMap extends StatefulWidget {
  const BodyMap({
    super.key,
    required this.colorOf,
    this.selected,
    this.onSelect,
    this.pulsing = const {},
    this.height = 300,
    this.semanticLabel,
  });

  /// `null` = the neutral body colour.
  final Color? Function(core.Muscle muscle) colorOf;
  final core.Muscle? selected;
  final ValueChanged<core.Muscle?>? onSelect;
  final Set<core.Muscle> pulsing;
  final double height;
  final String? semanticLabel;

  @override
  State<BodyMap> createState() => _BodyMapState();
}

class _BodyMapState extends State<BodyMap> with TickerProviderStateMixin {
  late final _wash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _wash.value = 1;
    } else if (_wash.isDismissed) {
      _wash.forward();
    }
    if (Motion.loops(context)) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _wash.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _tap(Offset at, Size size) {
    final scale = size.height / 240;
    final gap = _BodyPainter.left(size, scale);
    for (final (paths, x) in [
      (_Shapes.frontPaths, gap),
      (_Shapes.backPaths, gap + _BodyPainter.pitch * scale),
    ]) {
      final p = Offset((at.dx - x) / scale, at.dy / scale);
      for (final (m, path) in paths) {
        // A finger is bigger than a biceps.
        if (path.contains(p) ||
            path.getBounds().inflate(1).contains(p) && _near(path, p)) {
          HapticFeedback.selectionClick();
          widget.onSelect!(m == widget.selected ? null : m);
          return;
        }
      }
    }
    widget.onSelect!(null);
  }

  static bool _near(Path path, Offset p) {
    for (var a = 0; a < 8; a++) {
      final d = Offset.fromDirection(a * math.pi / 4, 4);
      if (path.contains(p + d)) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.semanticLabel,
    image: true,
    child: LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, widget.height);
        return GestureDetector(
          onTapUp: widget.onSelect == null
              ? null
              : (d) => _tap(d.localPosition, size),
          child: RepaintBoundary(
            child: CustomPaint(
              size: size,
              painter: _BodyPainter(
                wash: _wash,
                pulse: _pulse,
                colors: {
                  for (final m in core.Muscle.values) m: ?widget.colorOf(m),
                },
                selected: widget.selected,
                pulsing: widget.pulsing,
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _BodyPainter extends CustomPainter {
  _BodyPainter({
    required this.wash,
    required this.pulse,
    required this.colors,
    required this.selected,
    required this.pulsing,
  }) : super(repaint: Listenable.merge([wash, pulse]));

  final Animation<double> wash;
  final Animation<double> pulse;
  final Map<core.Muscle, Color> colors;
  final core.Muscle? selected;
  final Set<core.Muscle> pulsing;

  /// Distance between the two figures, in figure units.
  static const pitch = 124.0;
  static double left(Size size, double scale) =>
      (size.width - (pitch + 120) * scale) / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 240;
    canvas
      ..translate(left(size, scale), 0)
      ..scale(scale);
    _figure(canvas, _Shapes.frontPaths);
    canvas.translate(pitch, 0);
    _figure(canvas, _Shapes.backPaths);
  }

  void _figure(Canvas canvas, List<(core.Muscle, Path)> muscles) {
    // Every shape with a thick edge makes one connected silhouette.
    final edge = Paint()
      ..color = const Color(0xFF232831)
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 4;
    final fill = Paint()..color = const Color(0xFF232831);
    for (final path in [_Shapes.body, for (final (_, p) in muscles) p]) {
      canvas
        ..drawPath(path, edge)
        ..drawPath(path, fill);
    }
    const idle = Color(0xFF39404B);
    for (final (muscle, path) in muscles) {
      final y = path.getBounds().center.dy / 240;
      final t = Curves.easeOutCubic.transform(
        ((wash.value * 1.6 - y * 0.9) / 0.6).clamp(0, 1),
      );
      final target = colors[muscle] ?? idle;
      final on = selected == null || selected == muscle;
      var color = Color.lerp(idle, target, t)!;
      if (!on) color = Color.lerp(color, idle, 0.65)!;
      if (pulsing.contains(muscle) && on) {
        canvas.drawPath(
          path,
          Paint()
            ..color = target.withValues(alpha: 0.5 * t * pulse.value)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
      }
      canvas.drawPath(path, Paint()..color = color);
      if (selected == muscle) {
        canvas.drawPath(
          path,
          Paint()
            ..color = AppColors.onSurface
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BodyPainter old) =>
      old.colors.toString() != colors.toString() ||
      old.selected != selected ||
      old.pulsing.length != pulsing.length;
}
