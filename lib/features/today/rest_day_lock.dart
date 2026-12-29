import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/widgets/motion.dart';

/// Locks the workout card on a rest day (owner, 2026-12-29): the card blurs
/// behind a padlock with a few kind words. A tap on the padlock opens it.
class RestDayLock extends StatelessWidget {
  const RestDayLock({
    super.key,
    required this.locked,
    required this.today,
    required this.onUnlock,
    required this.child,
  });

  final bool locked;
  final DateTime today;
  final VoidCallback onUnlock;
  final Widget child;

  /// One per day, in turn.
  static const words = [
    ('Enjoy your rest day', 'You earned it. The weights will wait for you.'),
    ('Enjoy your free day', 'Feet up. Nothing to lift today.'),
    ('Day off, well deserved', 'Eat well, sleep well, come back stronger.'),
    ('Rest is part of the plan', 'Take it easy, the next workout can wait.'),
    ('Recharge mode: on', 'No sets, no reps, no rush.'),
  ];

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: locked ? 1 : 0),
    duration: Motion.reduced(context) ? Duration.zero : Motion.slow * 1.4,
    curve: Motion.curve,
    child: child,
    builder: (context, t, child) => Stack(
      alignment: Alignment.center,
      children: [
        IgnorePointer(
          ignoring: locked,
          child: ExcludeSemantics(
            excluding: locked,
            child: Opacity(
              opacity: 1 - 0.65 * t,
              child: ImageFiltered(
                enabled: t > 0,
                imageFilter: ImageFilter.blur(sigmaX: 5 * t, sigmaY: 5 * t),
                child: child,
              ),
            ),
          ),
        ),
        if (t > 0) Opacity(opacity: t, child: _words(context)),
      ],
    ),
  );

  Widget _words(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final day =
        DateTime.utc(
          today.year,
          today.month,
          today.day,
        ).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final (title, line) = words[day % words.length];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Unlock today',
            child: Pressable(
              semanticLabel: 'Unlock today',
              onTap: locked
                  ? () {
                      HapticFeedback.mediumImpact();
                      onUnlock();
                    }
                  : null,
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
                      blurRadius: 40,
                    ),
                  ],
                ),
                // Springs open while the card comes back.
                child: AnimatedSwitcher(
                  duration: Motion.normal,
                  transitionBuilder: (child, a) =>
                      ScaleTransition(scale: a, child: child),
                  child: Icon(
                    locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                    key: ValueKey(locked),
                    size: 42,
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(title, textAlign: TextAlign.center, style: text.headlineMedium),
          const SizedBox(height: 6),
          Text(line, textAlign: TextAlign.center, style: text.bodyLarge),
          const SizedBox(height: 18),
          Text(
            'Changed your mind? Tap the lock to train.',
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
