import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// "Latihan selesai!" mark: a burst of lime particles spreads out, the disc
/// grows with a shock-wave ring, then the check is drawn stroke by stroke
/// (owner, 2026-12-24: "partikel menyebar lalu shape check-nya").
///
/// One controller drives every phase, so tests can settle. With reduced
/// motion the finished mark is shown at once, without particles.
class CelebrationCheck extends StatefulWidget {
  const CelebrationCheck({super.key, this.diameter = 120});

  /// Diameter of the lime disc. The particles need about twice as much room.
  final double diameter;

  @override
  State<CelebrationCheck> createState() => _CelebrationCheckState();
}

class _CelebrationCheckState extends State<CelebrationCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  final _particles = _Particle.burst(math.Random(7), 34);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.diameter * 2.2;
    return Semantics(
      label: 'Workout complete',
      image: true,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(side),
          painter: _CelebrationPainter(
            _controller,
            _particles,
            showParticles: !Motion.reduced(context),
          ),
        ),
      ),
    );
  }
}

class _Particle {
  const _Particle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.delay,
    required this.color,
    required this.square,
    required this.spin,
  });

  /// Evenly spread around the disc, with a little jitter.
  static List<_Particle> burst(math.Random rnd, int count) {
    const colors = [
      AppColors.primary,
      AppColors.primary,
      AppColors.primaryDim,
      Color(0xFF7A9900),
      AppColors.onSurface,
    ];
    return [
      for (var i = 0; i < count; i++)
        _Particle(
          angle: i / count * 2 * math.pi + rnd.nextDouble() * 0.4,
          distance: 0.65 + rnd.nextDouble() * 0.65,
          size: 2.5 + rnd.nextDouble() * 4,
          delay: rnd.nextDouble() * 0.14,
          color: colors[rnd.nextInt(colors.length)],
          square: rnd.nextInt(3) == 0,
          spin: (rnd.nextDouble() - 0.5) * 8,
        ),
    ];
  }

  final double angle;

  /// Travel beyond the disc edge, in disc radii.
  final double distance;
  final double size;

  /// Start, as a fraction of the whole animation.
  final double delay;
  final Color color;
  final bool square;
  final double spin;
}

class _CelebrationPainter extends CustomPainter {
  _CelebrationPainter(
    this.animation,
    this.particles, {
    required this.showParticles,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final List<_Particle> particles;
  final bool showParticles;

  /// [curve] applied to the part of the animation between [from] and [to].
  double _phase(double from, double to, Curve curve) =>
      curve.transform(((animation.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2.2 / 2;

    // Particles, behind the disc: fly out fast, drift down, fade and shrink.
    if (showParticles) {
      for (final p in particles) {
        final local = ((animation.value - p.delay) / 0.6).clamp(0.0, 1.0);
        if (local <= 0 || local >= 1) continue;
        final travel = Curves.easeOutCubic.transform(local);
        final dir = Offset(math.cos(p.angle), math.sin(p.angle));
        final pos =
            center +
            dir * (radius * (0.5 + p.distance * travel)) +
            Offset(0, radius * 0.25 * local * local);
        final alpha = local < 0.55 ? 1.0 : 1 - (local - 0.55) / 0.45;
        final s = p.size * (1 - 0.45 * local);
        final paint = Paint()..color = p.color.withValues(alpha: alpha);
        if (p.square) {
          canvas
            ..save()
            ..translate(pos.dx, pos.dy)
            ..rotate(p.spin * local);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: s * 2, height: s * 2),
              Radius.circular(s * 0.5),
            ),
            paint,
          );
          canvas.restore();
        } else {
          canvas.drawCircle(pos, s, paint);
        }
      }

      // Shock-wave ring.
      final wave = _phase(0.08, 0.6, Curves.easeOutCubic);
      if (wave > 0 && wave < 1) {
        canvas.drawCircle(
          center,
          radius * (1 + 0.85 * wave),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6 * (1 - wave)
            ..color = AppColors.primary.withValues(alpha: 0.5 * (1 - wave)),
        );
      }
    }

    // Disc with a soft glow; grows with a light overshoot.
    final grow = _phase(0.0, 0.42, Curves.easeOutBack);
    if (grow <= 0) return;
    final r = radius * grow;
    canvas.drawCircle(
      center,
      r * 1.08,
      Paint()
        ..color = AppColors.primary.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
    );
    canvas.drawCircle(center, r, Paint()..color = AppColors.primary);

    // The check, drawn from the short stroke to the long one.
    final draw = _phase(0.36, 0.8, Curves.easeInOutCubic);
    if (draw <= 0) return;
    final check = Path()
      ..moveTo(center.dx - radius * 0.4, center.dy + radius * 0.02)
      ..lineTo(center.dx - radius * 0.1, center.dy + radius * 0.32)
      ..lineTo(center.dx + radius * 0.42, center.dy - radius * 0.3);
    final metric = check.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * draw),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.17
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.onPrimary,
    );
  }

  @override
  bool shouldRepaint(_CelebrationPainter old) =>
      old.animation != animation || old.showParticles != showParticles;
}
