import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/catalog.dart';
import '../theme.dart';

/// Path from drawing commands and their numbers (absolute M L Q C A Z).
Path buildPath(String commands, List<double> n) {
  final path = Path();
  var i = 0;
  for (final c in commands.codeUnits) {
    switch (String.fromCharCode(c)) {
      case 'M':
        path.moveTo(n[i], n[i + 1]);
        i += 2;
      case 'L':
        path.lineTo(n[i], n[i + 1]);
        i += 2;
      case 'Q':
        path.quadraticBezierTo(n[i], n[i + 1], n[i + 2], n[i + 3]);
        i += 4;
      case 'C':
        path.cubicTo(n[i], n[i + 1], n[i + 2], n[i + 3], n[i + 4], n[i + 5]);
        i += 6;
      case 'A':
        path.arcToPoint(
          Offset(n[i + 5], n[i + 6]),
          radius: Radius.elliptical(n[i], n[i + 1]),
          rotation: n[i + 2],
          largeArc: n[i + 3] > 0.5,
          clockwise: n[i + 4] > 0.5,
        );
        i += 7;
      case 'Z':
        path.close();
    }
  }
  return path;
}

class _Op {
  _Op(List<dynamic> json)
    : kind = json[0] as String,
      color = Color(
        0xFF000000 | int.parse((json[1] as String).substring(1), radix: 16),
      ),
      muscle = json[2] == 1,
      commands = json[3] as String,
      extra = (json[4] as num).toDouble(),
      keys = switch (json[5]) {
        final List<dynamic> l when l.isNotEmpty && l.first is List => [
          for (final k in l) _numbers(k as List),
        ],
        final List<dynamic> l => [_numbers(l)],
        _ => const [],
      };

  static Float64List _numbers(List<dynamic> l) =>
      Float64List.fromList([for (final v in l) (v as num).toDouble()]);

  final String kind;
  final Color color;
  final bool muscle;
  final String commands;
  final double extra;

  /// One entry for a fixed shape, otherwise one per keyframe.
  final List<Float64List> keys;
  late final _fixedPath = keys.length == 1 && commands.isNotEmpty
      ? buildPath(commands, keys.first)
      : null;

  List<double> at(double t, {required bool loop}) {
    if (keys.length == 1) return keys.first;
    final p = loop ? (t % 1) * keys.length : t * (keys.length - 1);
    final i = p.floor().clamp(0, keys.length - 1);
    final f = p - i;
    final a = keys[i];
    final b =
        keys[loop ? (i + 1) % keys.length : math.min(i + 1, keys.length - 1)];
    return [for (var j = 0; j < a.length; j++) a[j] + (b[j] - a[j]) * f];
  }
}

/// A moving exercise picture (`assets/motion/<code>.json`, written by
/// tools/illustrations/animate.mjs).
class MotionClip {
  MotionClip.parse(String source) : this._(jsonDecode(source) as Map);

  MotionClip._(Map<dynamic, dynamic> json)
    : loop = json['loop'] as bool,
      up = (json['up'] as num).toDouble(),
      down = (json['down'] as num).toDouble(),
      still = (json['still'] as num).toDouble(),
      _ops = [for (final o in json['ops'] as List) _Op(o as List)];

  static final _cache = <String, Future<MotionClip>>{};

  static Future<MotionClip> load(String asset) =>
      _cache[asset] ??= rootBundle.loadString(asset).then(MotionClip.parse);

  final bool loop;

  /// Seconds to lift and to lower.
  final double up;
  final double down;

  /// Position of the still picture in the rep.
  final double still;
  final List<_Op> _ops;

  /// Rest at both ends of a rep.
  static const _pause = 0.28;

  double get seconds => loop ? up : up + down + 2 * _pause;

  /// Position in the rep (0 stretched, 1 contracted) after [s] seconds:
  /// a quick lift, a slow controlled way back.
  double positionAt(double s) {
    if (loop) return s / up;
    if (s < _pause) return 0;
    if (s < _pause + up) {
      return Curves.easeInOutCubic.transform((s - _pause) / up);
    }
    if (s < 2 * _pause + up) return 1;
    return 1 -
        Curves.easeInOutSine.transform(
          ((s - 2 * _pause - up) / down).clamp(0, 1),
        );
  }

  void paint(Canvas canvas, double t) {
    final effort = loop ? 0.6 : t;
    for (final op in _ops) {
      final n = op.at(t, loop: loop);
      final paint = Paint()
        ..isAntiAlias = true
        ..color = op.muscle
            ? Color.lerp(
                Color.lerp(op.color, const Color(0xFF7A4A3C), 0.55),
                Color.lerp(op.color, const Color(0xFFFFE0C2), 0.18),
                effort,
              )!
            : op.color;
      switch (op.kind) {
        case 'p':
          final path = op._fixedPath ?? buildPath(op.commands, n);
          if (op.muscle && effort > 0.3) {
            canvas.drawPath(
              path,
              Paint()
                ..color = const Color(0xFFFF6B3D)
                    .withValues(alpha: 0.55 * (effort - 0.3) / 0.7)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
            );
          }
          canvas.drawPath(path, paint);
        case 's':
          canvas.drawPath(
            op._fixedPath ?? buildPath(op.commands, n),
            paint
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = op.extra,
          );
        case 'e':
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(n[0], n[1]),
              width: n[2] * 2,
              height: n[3] * 2,
            ),
            paint..color = paint.color.withValues(alpha: op.extra),
          );
        case 'r':
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(n[0], n[1], n[2], n[3]),
              Radius.circular(n[4]),
            ),
            paint,
          );
        case 'l':
          canvas.drawLine(
            Offset(n[0], n[1]),
            Offset(n[2], n[3]),
            paint
              ..strokeCap = StrokeCap.round
              ..strokeWidth = op.extra,
          );
      }
    }
  }
}

/// The exercise as a moving picture: the rep at a good tempo, with the target
/// muscle lighting up as it contracts. Tap to pause. With reduced motion (and
/// until the file is loaded) it is the still picture.
class ExerciseMotion extends StatefulWidget {
  const ExerciseMotion(this.exercise, {super.key});

  final Exercise exercise;

  @override
  State<ExerciseMotion> createState() => _ExerciseMotionState();
}

class _ExerciseMotionState extends State<ExerciseMotion>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  MotionClip? _clip;
  bool _paused = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(ExerciseMotion old) {
    super.didUpdateWidget(old);
    if (old.exercise.code == widget.exercise.code) return;
    _controller.stop();
    _clip = null;
    _paused = false;
    _load();
  }

  Future<void> _load() async {
    if (!Motion.loops(context)) {
      _controller.stop();
      _clip = null;
      return;
    }
    if (_clip != null) return;
    final code = widget.exercise.code;
    final MotionClip clip;
    try {
      clip = await MotionClip.load(widget.exercise.motionAsset);
    } on Object catch (e) {
      debugPrint('No motion for $code: $e');
      return;
    }
    if (!mounted || widget.exercise.code != code || _clip != null) return;
    if (!Motion.loops(context)) return;
    setState(() => _clip = clip);
    _controller
      ..duration = Duration(milliseconds: (clip.seconds * 1000).round())
      ..repeat();
  }

  void _toggle() {
    HapticFeedback.selectionClick();
    setState(() => _paused = !_paused);
    _paused ? _controller.stop() : _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clip = _clip;
    if (clip == null) {
      return SvgPicture.asset(
        widget.exercise.illustrationAsset,
        semanticsLabel: widget.exercise.name,
      );
    }
    return Semantics(
      image: true,
      label: widget.exercise.name,
      hint: _paused ? 'Tap to play' : 'Tap to pause',
      child: GestureDetector(
        onTap: _toggle,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: RepaintBoundary(
                  child: CustomPaint(painter: _ClipPainter(clip, _controller)),
                ),
              ),
            ),
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: _paused ? 1 : 0,
                duration: Motion.fast,
                child: const CircleAvatar(
                  radius: 26,
                  backgroundColor: Color(0xCC0F1115),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    size: 32,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClipPainter extends CustomPainter {
  _ClipPainter(this.clip, this.time) : super(repaint: time);

  final MotionClip clip;
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 512, size.height / 512);
    clip.paint(canvas, clip.positionAt(time.value * clip.seconds));
  }

  @override
  bool shouldRepaint(_ClipPainter old) => old.clip != clip;
}
