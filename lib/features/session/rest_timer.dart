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

  /// Time since the end; zero while resting.
  Duration overtime(DateTime now) {
    final over = now.difference(endsAt);
    return over.isNegative ? Duration.zero : over;
  }

  /// After this the rest is forgotten rather than counted (a workout that was
  /// left open).
  static const maxOvertime = Duration(minutes: 15);

  /// "1:24" left, or "-0:12" once it is over.
  String clock(DateTime now) {
    final over = overtime(now).inSeconds;
    final seconds = over > 0
        ? over
        : (remaining(now).inMilliseconds / 1000).ceil();
    return '${over > 0 ? '-' : ''}${seconds ~/ 60}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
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

  /// Skip the rest, or stop counting its overtime.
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

  /// The rest was seen running here, so its end is news.
  bool _running = false;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  DateTime get _now => ref.read(clockProvider)();

  void _sync(RestState? state) {
    if (state == null || state.remaining(_now) == Duration.zero) {
      _ticker?.cancel();
      _ticker = null;
      if (state != null && _running) HapticFeedback.heavyImpact();
      _running = false;
      return;
    }
    _running = true;
    _ticker ??= Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(restTimerProvider);
    _sync(state);

    Widget child = const SizedBox(width: double.infinity);
    // Over: nothing here. The notification says so, and the bubble on the
    // other tabs counts the overtime (owner, 2026-12-29).
    if (state != null && _running) {
      child = _Banner(
        key: const ValueKey('rest'),
        state: state,
        now: _now,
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
    required this.now,
    required this.onOpen,
    required this.onAdd,
    required this.onStop,
  });

  final RestState state;
  final DateTime now;

  /// Opens the full-screen timer.
  final VoidCallback onOpen;
  final VoidCallback onAdd;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final clock = state.clock(now);
    final left = state.remaining(now);
    final progress = state.totalSeconds == 0
        ? 1.0
        : 1 - left.inMilliseconds / (state.totalSeconds * 1000);

    return Semantics(
      label: 'Resting, $clock left',
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: ProgressRing(value: progress, size: 40, stroke: 4),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rest $clock',
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      'Next: ${state.next}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: onAdd, child: const Text('+30 s')),
              IconButton(
                onPressed: onStop,
                tooltip: 'Skip rest',
                icon: const Icon(
                  Icons.skip_next_rounded,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
