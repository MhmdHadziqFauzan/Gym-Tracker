import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'motion.dart';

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
                AnimatedSwitcher(
                  duration: Motion.fast,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.85, end: 1.0).animate(a),
                      child: child,
                    ),
                  ),
                  child: Text(value, key: ValueKey(value), style: style),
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

class StepButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Pressable(
      onTap: onTap,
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
