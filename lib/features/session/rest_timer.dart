import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../data/rest_alerts.dart';
import 'rest_focus.dart';

final restAlertsProvider = Provider<RestAlerts>(
  (ref) => LocalRestAlerts(FlutterLocalNotificationsPlugin()),
);

/// A running rest. The truth is [endsAt], not a tick count, so the timer is
/// still right after the app was in the background (spec 8.2).
class RestState {
  const RestState({
    required this.endsAt,
    required this.totalSeconds,
    required this.next,
  });

  final DateTime endsAt;
  final int totalSeconds;

  /// What comes after the rest, e.g. "Set 2 Lat Pulldown".
  final String next;

  Duration remaining(DateTime now) {
    final left = endsAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }
}

class RestTimer extends Notifier<RestState?> {
  @override
  RestState? build() {
    ref.read(restAlertsProvider).listen(_changedOutside);
    return null;
  }

  /// "+30 s" or "Skip rest" on the notification, which is up to date itself.
  void _changedOutside(DateTime? endsAt) {
    final s = state;
    if (s == null) return;
    state = endsAt == null
        ? null
        : RestState(
            endsAt: endsAt,
            totalSeconds:
                s.totalSeconds + endsAt.difference(s.endsAt).inSeconds,
            next: s.next,
          );
  }

  DateTime _now() => ref.read(clockProvider)();

  void start(int seconds, {required String next}) {
    if (seconds <= 0) return;
    final endsAt = _now().add(Duration(seconds: seconds));
    state = RestState(endsAt: endsAt, totalSeconds: seconds, next: next);
    unawaited(ref.read(restAlertsProvider).start(endsAt: endsAt, next: next));
  }

  void addSeconds(int seconds) {
    final s = state;
    if (s == null) return;
    // Extending a finished rest restarts it from now.
    final base = s.endsAt.isAfter(_now()) ? s.endsAt : _now();
    final endsAt = base.add(Duration(seconds: seconds));
    state = RestState(
      endsAt: endsAt,
      totalSeconds: s.totalSeconds + seconds,
      next: s.next,
    );
    unawaited(ref.read(restAlertsProvider).start(endsAt: endsAt, next: s.next));
  }

  /// Skip the rest or dismiss the "time is up" banner.
  void stop() {
    if (state == null) return;
    state = null;
    unawaited(ref.read(restAlertsProvider).cancel());
  }
}

final restTimerProvider = NotifierProvider<RestTimer, RestState?>(
  RestTimer.new,
);

/// The minimized rest: "Rest 1:24" with a progress ring, +30 s and skip.
/// Slides in above the session content and pushes it down, so nothing is
/// covered. A tap opens the full screen again.
class RestBanner extends ConsumerStatefulWidget {
  const RestBanner({super.key});

  @override
  ConsumerState<RestBanner> createState() => _RestBannerState();
}

class _RestBannerState extends ConsumerState<RestBanner> {
  Timer? _ticker;
  bool _alerted = false;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _sync(RestState? state) {
    if (state == null) {
      _ticker?.cancel();
      _ticker = null;
      _alerted = false;
      return;
    }
    _ticker ??= Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(restTimerProvider);
    _sync(state);
    final now = ref.watch(clockProvider)();

    Widget child = const SizedBox(width: double.infinity);
    if (state != null) {
      final left = state.remaining(now);
      final done = left == Duration.zero;
      if (done && !_alerted) {
        _alerted = true;
        HapticFeedback.heavyImpact();
        // The "time is up" banner leaves by itself after a few seconds.
        Future.delayed(const Duration(seconds: 6), () {
          if (mounted && ref.read(restTimerProvider) == state) {
            ref.read(restTimerProvider.notifier).stop();
          }
        });
      } else if (!done) {
        _alerted = false;
      }
      child = _Banner(
        key: const ValueKey('rest'),
        state: state,
        left: left,
        done: done,
        onOpen: () => showRestFocus(context),
        onAdd: () =>
            ref.read(restTimerProvider.notifier).addSeconds(restAddSeconds),
        onStop: () => ref.read(restTimerProvider.notifier).stop(),
      );
    }

    return AnimatedSize(
      duration: Motion.normal,
      curve: Motion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(duration: Motion.normal, child: child),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.state,
    required this.left,
    required this.done,
    required this.onOpen,
    required this.onAdd,
    required this.onStop,
  });

  final RestState state;
  final Duration left;
  final bool done;

  /// Opens the full-screen timer.
  final VoidCallback onOpen;
  final VoidCallback onAdd;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final seconds = (left.inMilliseconds / 1000).ceil();
    final clock =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final progress = state.totalSeconds == 0
        ? 1.0
        : 1 - left.inMilliseconds / (state.totalSeconds * 1000);

    return Semantics(
      liveRegion: done,
      label: done ? 'Rest over' : 'Resting, $clock left',
      child: GestureDetector(
        onTap: done ? null : onOpen,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          decoration: BoxDecoration(
            color: done ? AppColors.primary : AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(
              color: done
                  ? AppColors.primary
                  : AppColors.primary.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: done
                    ? const Icon(
                        Icons.notifications_active_rounded,
                        color: AppColors.onPrimary,
                      )
                    : ProgressRing(value: progress, size: 40, stroke: 4),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      done ? 'Rest over!' : 'Rest $clock',
                      style: text.titleMedium?.copyWith(
                        color: done ? AppColors.onPrimary : null,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      'Next: ${state.next}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: done
                            ? AppColors.onPrimary
                            : AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (!done)
                TextButton(onPressed: onAdd, child: const Text('+30 s')),
              IconButton(
                onPressed: onStop,
                tooltip: done ? 'Close' : 'Skip rest',
                icon: Icon(
                  done ? Icons.close_rounded : Icons.skip_next_rounded,
                  color: done
                      ? AppColors.onPrimary
                      : AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
