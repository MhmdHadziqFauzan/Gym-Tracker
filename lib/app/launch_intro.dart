import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Tests turn the launch animation off.
final launchIntroProvider = Provider<bool>((ref) => true);

/// Plays once per app start, not when the app comes back from the background
/// (owner, 2026-12-28). It starts as the Android launch screen, loads the
/// barbell of the logo, then opens up to the app, which is already loading
/// underneath. A tap skips it.
class LaunchIntro extends ConsumerStatefulWidget {
  const LaunchIntro({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LaunchIntro> createState() => _LaunchIntroState();
}

class _LaunchIntroState extends ConsumerState<LaunchIntro>
    with SingleTickerProviderStateMixin {
  static const _length = Duration(milliseconds: 2000);

  /// Where the app starts to show.
  static const _reveal = 0.78;

  late final _controller = AnimationController(vsync: this, duration: _length)
    ..addStatusListener((status) {
      if (status.isCompleted) setState(() => _done = true);
    });
  late bool _done = !ref.read(launchIntroProvider);

  @override
  void initState() {
    super.initState();
    if (_done) return;
    // The first frame is the slow one: start after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Motion.reduced(context)) {
        setState(() => _done = true);
      } else {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _skip() {
    if (_controller.value < _reveal) _controller.forward(from: _reveal);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (!_done)
        ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _skip,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => _frame(context, _controller.value),
            ),
          ),
        ),
    ],
  );

  Widget _frame(BuildContext context, double t) {
    final open = _part(t, _reveal, 1, Curves.easeInOutCubic);
    final name = _part(t, 0.44, 0.62, Curves.easeOutCubic);
    return ClipPath(
      clipper: _Hole(open),
      child: ColoredBox(
        color: AppColors.surface,
        child: Opacity(
          opacity: 1 - _part(t, _reveal, 0.92),
          child: Transform.scale(
            scale: 1 + open * 0.5,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Same size and place as the Android launch screen.
                CustomPaint(
                  size: const Size.square(288),
                  painter: LogoPainter(t),
                ),
                Transform.translate(
                  offset: Offset(0, 128 + 18 * (1 - name)),
                  child: Opacity(
                    opacity: name,
                    child: Text(
                      'Gym-Tracker',
                      textScaler: TextScaler.noScaling,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(decoration: TextDecoration.none),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Progress of the part [from]..[to] of [t], 0..1.
double _part(double t, double from, double to, [Curve curve = Curves.linear]) =>
    curve.transform(((t - from) / (to - from)).clamp(0, 1));

/// Everything except a circle that grows from the middle.
class _Hole extends CustomClipper<Path> {
  const _Hole(this.open);

  final double open;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addOval(
      Rect.fromCircle(
        center: size.center(Offset.zero),
        radius: size.longestSide * 0.6 * open,
      ),
    );

  @override
  bool shouldReclip(_Hole old) => old.open != open;
}

/// The app logo (tools/illustrations/brand.mjs): complete at 0, unloaded,
/// then loaded again plate by plate.
class LogoPainter extends CustomPainter {
  const LogoPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 108);
    canvas.translate(54, 54);
    final fill = Paint()..color = AppColors.primary;

    // 1 = on the bar, 0 = off to the side.
    double plate(double out, double back) => t < back
        ? 1 - _part(t, out, out + 0.1, Curves.easeInCubic)
        : _part(t, back, back + 0.11, Curves.easeOutBack);
    final small = plate(0, 0.34);
    final big = plate(0.05, 0.21);
    final level = t < 0.45
        ? 1 - _part(t, 0.02, 0.18, Curves.easeInOutCubic)
        : _part(t, 0.45, 0.62, Curves.easeOutBack);

    canvas.save();
    canvas.rotate(-35 * math.pi / 180 * level);
    void box(double x, double w, double h, double r) => canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, 0), width: w, height: h),
        Radius.circular(r),
      ),
      fill,
    );
    box(0, 42, 6.4, 2);
    for (final side in const [-1.0, 1.0]) {
      for (final (x, w, h, r, on) in [
        (12.5, 6.6, 28.0, 2.6, big),
        (21.1, 5.8, 18.0, 2.4, small),
      ]) {
        fill.color = AppColors.primary.withValues(alpha: on.clamp(0, 1));
        box(side * (x + 22 * (1 - on)), w, h, r);
      }
      fill.color = AppColors.primary;
    }
    canvas.restore();

    // The open ring: runs out, then is drawn again.
    const start = 97 * math.pi / 180;
    const sweep = 276 * math.pi / 180;
    final gone = _part(t, 0, 0.18, Curves.easeInCubic);
    final drawn = _part(t, 0.46, 0.68, Curves.easeInOutCubic);
    final ring = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.4;
    final circle = Rect.fromCircle(center: Offset.zero, radius: 31.2);
    if (drawn > 0) {
      canvas.drawArc(circle, start, sweep * drawn, false, ring);
    } else if (gone < 1) {
      canvas.drawArc(
        circle,
        start + sweep * gone,
        sweep * (1 - gone),
        false,
        ring,
      );
    }
  }

  @override
  bool shouldRepaint(LogoPainter old) => old.t != t;
}
