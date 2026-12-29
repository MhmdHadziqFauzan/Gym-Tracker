import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';

/// A page of its own while the workout is paused (owner, 2026-12-29: mostly
/// for prayer), in the style of the rest day. The session stays alive below,
/// so nothing typed in is lost.
class PauseCover extends ConsumerWidget {
  const PauseCover({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(todaySessionProvider);
    final paused = session != null && session.isPaused;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: paused,
          child: TickerMode(enabled: !paused, child: child),
        ),
        AnimatedSwitcher(
          duration: Motion.reduced(context) ? Duration.zero : Motion.slow,
          child: paused
              ? _PausePage(key: ValueKey(session.pausedAt), session: session)
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _PausePage extends ConsumerStatefulWidget {
  const _PausePage({super.key, required this.session});

  final SessionInfo session;

  @override
  ConsumerState<_PausePage> createState() => _PausePageState();
}

class _PausePageState extends ConsumerState<_PausePage> {
  /// Prayer first, then one after the other.
  static const _words = [
    ('Time to pray?', 'Take all the time you need. The weights will wait.'),
    ('Nature calls?', 'Go ahead. Training feels better without holding it.'),
    ('Have a sip of water', 'Small sips now, stronger sets later.'),
    ('Breathe for a moment', 'In through the nose, slowly out. Nice.'),
    ('Be a little thankful', 'A healthy body to train with is a gift.'),
    ('No rush at all', 'What matters most comes first. This can wait.'),
  ];
  static const _wordSeconds = 12;

  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  void _resume() {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    HapticFeedback.mediumImpact();
    ref
        .read(sessionRepositoryProvider)
        .resumeSession(
          uid,
          widget.session.id,
          pausedSeconds: widget.session.pausedSecondsAt(
            ref.read(clockProvider)(),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final session = widget.session;
    final now = ref.watch(clockProvider)();
    final gone = now.difference(session.pausedAt ?? now);
    final time = gone.isNegative ? Duration.zero : gone;
    final (title, line) =
        _words[time.inSeconds ~/ _wordSeconds % _words.length];
    final muted = text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant);
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            children: [
              Text(
                'Paused for',
                style: text.titleMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              FittedBox(
                child: Text(
                  formatClock(time),
                  semanticsLabel: 'Paused for ${formatClock(time)}',
                  style: text.displayLarge?.copyWith(
                    fontSize: 84,
                    height: 1.15,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              AnimatedSwitcher(
                duration: Motion.slow,
                child: Column(
                  key: ValueKey(title),
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: text.headlineMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      line,
                      textAlign: TextAlign.center,
                      style: text.bodyLarge,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              Tooltip(
                message: 'Resume workout',
                child: Pressable(
                  semanticLabel: 'Resume workout',
                  onTap: _resume,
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
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 48,
                      color: AppColors.onPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Back already? Tap to continue.',
                textAlign: TextAlign.center,
                style: muted,
              ),
              const SizedBox(height: 4),
              if (session.workoutTime(now) case final done?)
                Text(
                  'Workout time stopped at ${formatClock(done)}',
                  textAlign: TextAlign.center,
                  style: muted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
