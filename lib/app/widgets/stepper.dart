import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'motion.dart';
import 'rolling_number.dart';

/// Round − / + buttons around a big value. Tapping the value calls
/// [onTapValue], e.g. to type a number.
class ValueStepper extends StatelessWidget {
  const ValueStepper({
    super.key,
    required this.value,
    required this.unit,
    required this.onMinus,
    required this.onPlus,
    this.onTapValue,
    this.large = true,
    this.semanticLabel,
  });

  final String value;
  final String unit;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final VoidCallback? onTapValue;
  final bool large;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = (large ? text.displaySmall : text.headlineSmall)?.copyWith(
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        StepButton(
          icon: Icons.remove_rounded,
          onTap: onMinus,
          size: large ? 56 : 40,
          semanticLabel: 'Decrease ${semanticLabel ?? ''}'.trim(),
        ),
        Expanded(
          child: Pressable(
            onTap: onTapValue,
            semanticLabel: semanticLabel,
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: RollingNumber(value, style: style),
                ),
                Text(
                  unit,
                  style: text.labelMedium?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        StepButton(
          icon: Icons.add_rounded,
          onTap: onPlus,
          size: large ? 56 : 40,
          primary: true,
          semanticLabel: 'Increase ${semanticLabel ?? ''}'.trim(),
        ),
      ],
    );
  }
}

/// Tap for one step; hold to keep stepping, faster and faster.
class StepButton extends StatefulWidget {
  const StepButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 48,
    this.primary = false,
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final bool primary;
  final String? semanticLabel;

  @override
  State<StepButton> createState() => _StepButtonState();
}

class _StepButtonState extends State<StepButton> {
  Timer? _repeat;

  void _hold([int step = 0]) {
    if (widget.onTap == null) return _release();
    widget.onTap!();
    HapticFeedback.selectionClick();
    _repeat = Timer(
      Duration(milliseconds: step < 5 ? 160 : 70),
      () => _hold(step + 1),
    );
  }

  void _release() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final StepButton(:icon, :onTap, :size, :primary, :semanticLabel) = widget;
    final enabled = onTap != null;
    return Pressable(
      onTap: onTap,
      onHoldStart: enabled ? _hold : null,
      onHoldEnd: _release,
      semanticLabel: semanticLabel,
      child: AnimatedContainer(
        duration: Motion.fast,
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: primary && enabled
              ? AppColors.primary
              : AppColors.surfaceMuted,
        ),
        child: Icon(
          icon,
          size: size * 0.5,
          color: !enabled
              ? AppColors.onSurfaceVariant.withValues(alpha: 0.4)
              : primary
              ? AppColors.onPrimary
              : AppColors.onSurface,
        ),
      ),
    );
  }
}
