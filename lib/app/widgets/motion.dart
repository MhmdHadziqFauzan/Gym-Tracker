import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Fades and slides its child in once, after `index` stagger steps. No timers:
/// the delay is part of one controller, so tests can settle.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = const Offset(0, 16),
    this.duration = Motion.slow,
    this.scale = 1,
    this.curve = Motion.curve,
  });

  /// Pops in like an iOS card: grows on a spring.
  const FadeSlideIn.spring({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = const Offset(0, 36),
    this.scale = 0.86,
  }) : duration = const Duration(milliseconds: 700),
       curve = Motion.springy;

  final Widget child;

  /// Size at the start.
  final double scale;
  final Curve curve;
  final int index;
  final Offset offset;
  final Duration duration;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _t;

  @override
  void initState() {
    super.initState();
    final delay = Motion.stagger * math.min(widget.index, 10);
    final total = delay + widget.duration;
    _controller = AnimationController(vsync: this, duration: total);
    _t = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: widget.curve,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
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
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _t.value.clamp(0, 1),
      child: Transform.translate(
        offset: widget.offset * (1 - _t.value),
        child: Transform.scale(
          scale: widget.scale + (1 - widget.scale) * _t.value,
          child: child,
        ),
      ),
    ),
  );
}

/// Press feedback: scales to 0.97 while held (design reference), with a light
/// haptic tick on tap.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onHoldStart,
    this.onHoldEnd,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onHoldStart;
  final VoidCallback? onHoldEnd;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (widget.onTap == null || _down == down) return;
    setState(() => _down = down);
  }

  @override
  void didUpdateWidget(Pressable old) {
    super.didUpdateWidget(old);
    // Reached the end of a range while held down.
    if (widget.onTap == null) _down = false;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.onTap != null,
    label: widget.semanticLabel,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onLongPressStart: widget.onHoldStart == null
          ? null
          : (_) {
              _set(true);
              widget.onHoldStart!();
            },
      onLongPressEnd: widget.onHoldStart == null
          ? null
          : (_) {
              _set(false);
              widget.onHoldEnd?.call();
            },
      onLongPressCancel: widget.onHoldStart == null
          ? null
          : () {
              _set(false);
              widget.onHoldEnd?.call();
            },
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        // Down at once, back with a small spring.
        duration: _down ? Motion.fast : Motion.slow,
        curve: _down ? Motion.curve : Curves.easeOutBack,
        child: AnimatedOpacity(
          opacity: _down ? 0.85 : 1,
          duration: Motion.fast,
          child: widget.child,
        ),
      ),
    ),
  );
}

/// Circular progress that animates to [value] (0..1).
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 64,
    this.stroke = 7,
    this.child,
  });

  final double value;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.clamp(0, 1)),
    duration: Motion.reduced(context) ? Duration.zero : Motion.slow * 2,
    curve: Motion.emphasized,
    builder: (context, v, child) => CustomPaint(
      painter: _RingPainter(v, stroke),
      child: SizedBox.square(
        dimension: size,
        child: Center(child: child),
      ),
    ),
    child: child,
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke);

  final double value;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final track = Paint()
      ..color = AppColors.surfaceMuted
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(arc, 0, math.pi * 2, false, track);
    if (value <= 0) return;
    final fill = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(arc, -math.pi / 2, math.pi * 2 * value, false, fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.stroke != stroke;
}

/// Small rounded label, e.g. "REKOMENDASI".
class Tag extends StatelessWidget {
  const Tag(
    this.text, {
    super.key,
    this.icon,
    this.color = AppColors.surfaceMuted,
    this.foreground = AppColors.onSurface,
  });

  /// Lime tag on dark text.
  const Tag.primary(this.text, {super.key, this.icon})
    : color = AppColors.primary,
      foreground = AppColors.onPrimary;

  final String text;
  final IconData? icon;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ],
    ),
  );
}
