import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Slide the thumb from left to right to confirm. Harder to trigger by
/// accident than a button, which matters with sweaty hands mid-workout.
/// Screen readers get a plain tap action instead of the drag.
class SwipeToConfirm extends StatefulWidget {
  const SwipeToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.enabled = true,
    this.height = 64,
  });

  final String label;
  final VoidCallback onConfirmed;
  final bool enabled;
  final double height;

  @override
  State<SwipeToConfirm> createState() => _SwipeToConfirmState();
}

class _SwipeToConfirmState extends State<SwipeToConfirm>
    with TickerProviderStateMixin {
  /// Light that keeps running over the track, inviting the slide.
  late final _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Motion.loops(context) ? _shimmer.repeat() : _shimmer.stop();
  }

  /// Thumb position, 0 (start) .. 1 (end).
  late final AnimationController _position = AnimationController(
    vsync: this,
    duration: Motion.normal,
  );
  double _maxDrag = 1;
  bool _confirmed = false;

  static const _threshold = 0.82;

  @override
  void dispose() {
    _shimmer.dispose();
    _position.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled || _confirmed) return;
    final before = _position.value;
    _position.value = (before + details.primaryDelta! / _maxDrag).clamp(0, 1);
    // A tick when crossing the threshold, so the user feels it will fire.
    if (before < _threshold && _position.value >= _threshold) {
      HapticFeedback.selectionClick();
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.enabled || _confirmed) return;
    final fling = (details.primaryVelocity ?? 0) > 1200;
    if (_position.value >= _threshold || fling) {
      _confirm();
    } else {
      Motion.reduced(context)
          ? _position.value = 0
          : _position.animateWith(
              SpringSimulation(
                Motion.spring,
                _position.value,
                0,
                0,
                snapToEnd: true,
              ),
            );
    }
  }

  Future<void> _confirm() async {
    setState(() => _confirmed = true);
    HapticFeedback.heavyImpact();
    await _position.animateTo(1, curve: Motion.curve);
    widget.onConfirmed();
    if (!mounted) return;
    // Slide back with the check still showing, ready for the next exercise.
    await _position.animateTo(
      0,
      duration: Motion.slow * 2,
      curve: Motion.emphasized,
    );
    if (mounted) setState(() => _confirmed = false);
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final text = Theme.of(context).textTheme;
    final enabled = widget.enabled;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: enabled && !_confirmed ? _confirm : null,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          _maxDrag = (width - h).clamp(1, double.infinity);
          return GestureDetector(
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: _onDragEnd,
            child: AnimatedBuilder(
              animation: _position,
              builder: (context, _) {
                final p = _position.value;
                final left = p * _maxDrag;
                return AnimatedOpacity(
                  opacity: enabled ? 1 : 0.45,
                  duration: Motion.normal,
                  child: SizedBox(
                    height: h,
                    child: Stack(
                      children: [
                        // Track.
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(h),
                            ),
                          ),
                        ),
                        // Fill behind the thumb.
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: left + h,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(
                                alpha: 0.18 + 0.82 * p * p,
                              ),
                              borderRadius: BorderRadius.circular(h),
                            ),
                          ),
                        ),
                        // Label fades out as the thumb moves over it.
                        Positioned.fill(
                          child: Padding(
                            padding: EdgeInsets.only(left: h * 0.9, right: 16),
                            child: Center(
                              child: Opacity(
                                opacity: (1 - p * 1.6).clamp(0, 1),
                                child: _Shimmer(
                                  time: _shimmer,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          widget.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: text.titleMedium?.copyWith(
                                            color: AppColors.onSurface,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      const Icon(
                                        Icons.keyboard_double_arrow_right,
                                        color: AppColors.onSurfaceVariant,
                                        size: 20,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Thumb.
                        Positioned(
                          left: left,
                          top: 0,
                          bottom: 0,
                          width: h,
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: 18,
                                  ),
                                ],
                              ),
                              child: AnimatedSwitcher(
                                duration: Motion.normal,
                                transitionBuilder: (child, a) =>
                                    ScaleTransition(scale: a, child: child),
                                child: Icon(
                                  _confirmed
                                      ? Icons.check_rounded
                                      : Icons.arrow_forward_rounded,
                                  key: ValueKey(_confirmed),
                                  color: AppColors.onPrimary,
                                  size: 28,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _Shimmer extends StatelessWidget {
  const _Shimmer({required this.time, required this.child});

  final Animation<double> time;
  final Widget child;

  @override
  Widget build(BuildContext context) => Motion.loops(context)
      ? AnimatedBuilder(
          animation: time,
          child: child,
          builder: (context, child) => ShaderMask(
            shaderCallback: (rect) => LinearGradient(
              colors: const [Colors.white70, Colors.white, Colors.white70],
              begin: Alignment(time.value * 5 - 3, 0),
              end: Alignment(time.value * 5 - 1.6, 0),
            ).createShader(rect),
            child: child,
          ),
        )
      : child;
}
