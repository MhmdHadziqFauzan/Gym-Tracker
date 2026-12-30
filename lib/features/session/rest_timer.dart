import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../data/rest_alerts.dart';
import '../../domain/session.dart';
import 'rest_focus.dart';

final restAlertsProvider = Provider<RestAlerts>(
  (ref) => LocalRestAlerts(FlutterLocalNotificationsPlugin()),
);

/// A running rest. The truth is [endsAt], not a tick count, so the timer is
/// still right after the app was in the background (spec 8.2).
class RestState {
  const RestState({
    required this.startedAt,
    required this.endsAt,
    required this.totalSeconds,
    required this.next,
  });

  final DateTime startedAt;
  final DateTime endsAt;
  final int totalSeconds;

  /// What comes after the rest, e.g. "Set 2 Lat Pulldown".
  final String next;

  Duration remaining(DateTime now) {
    final left = endsAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Rest used up to [now], without the overtime.
  Duration taken(DateTime now) {
    final used = (now.isBefore(endsAt) ? now : endsAt).difference(startedAt);
    return used.isNegative ? Duration.zero : used;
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

/// Runs one rest at a time. However it ends, what was used of it is added to
/// the session: up to the planned end as rest, after it as over-rest.
class RestTimer extends Notifier<RestState?> {
  /// Today's session was looked at for a rest from before a restart.
  bool _restored = false;

  @override
  RestState? build() {
    ref.read(restAlertsProvider).listen(_changedOutside);
    ref.listen(todaySessionProvider, (_, session) {
      final rest = _left(session);
      if (rest != null && state == null) state = rest;
    });
    return _left(ref.read(todaySessionProvider));
  }

  /// The rest that was running when the phone closed the app.
  RestState? _left(SessionInfo? session) {
    if (_restored || session == null) return null;
    _restored = true;
    final rest = session.runningRest;
    if (rest == null || session.isFinished || session.isPaused) return null;
    return RestState(
      startedAt: rest.startedAt,
      endsAt: rest.endsAt,
      totalSeconds: rest.endsAt.difference(rest.startedAt).inSeconds,
      next: rest.next,
    );
  }

  /// "+30 s" or "Skip rest" on the notification, which is up to date itself.
  void _changedOutside(DateTime? endsAt) {
    final s = state;
    if (s == null) return;
    endsAt == null ? _settle() : _extend(s, endsAt);
  }

  void _extend(RestState s, DateTime endsAt) {
    final now = _now();
    // After its end it is a new rest; the over-rest in between counts.
    final again = s.overtime(now) > Duration.zero;
    if (again) _settle();
    _run(
      RestState(
        startedAt: again ? now : s.startedAt,
        endsAt: endsAt,
        totalSeconds: s.totalSeconds + endsAt.difference(s.endsAt).inSeconds,
        next: s.next,
      ),
    );
  }

  void _run(RestState rest) {
    _restored = true;
    state = rest;
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    ref
        .read(sessionRepositoryProvider)
        .saveRunningRest(
          uid,
          ref.read(todaySessionIdProvider),
          RunningRest(
            startedAt: rest.startedAt,
            endsAt: rest.endsAt,
            next: rest.next,
          ),
        );
  }

  /// Ends the rest and adds it to the session.
  void _settle() {
    final s = state;
    if (s == null) return;
    state = null;
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    final now = _now();
    final over = s.overtime(now);
    ref
        .read(sessionRepositoryProvider)
        .addRest(
          uid,
          ref.read(todaySessionIdProvider),
          restSeconds: s.taken(now).inSeconds,
          overRestSeconds:
              (over > RestState.maxOvertime ? RestState.maxOvertime : over)
                  .inSeconds,
        );
  }

  DateTime _now() => ref.read(clockProvider)();

  void start(int seconds, {required String next}) {
    if (seconds <= 0) return;
    _settle();
    final now = _now();
    final endsAt = now.add(Duration(seconds: seconds));
    _run(
      RestState(
        startedAt: now,
        endsAt: endsAt,
        totalSeconds: seconds,
        next: next,
      ),
    );
    unawaited(ref.read(restAlertsProvider).start(endsAt: endsAt, next: next));
  }

  void addSeconds(int seconds) {
    final s = state;
    if (s == null) return;
    // Extending a finished rest restarts it from now.
    final base = s.endsAt.isAfter(_now()) ? s.endsAt : _now();
    final endsAt = base.add(Duration(seconds: seconds));
    _extend(s, endsAt);
    unawaited(ref.read(restAlertsProvider).start(endsAt: endsAt, next: s.next));
  }

  /// Skip the rest, or stop counting its overtime: training goes on.
  void stop() {
    if (state == null) return;
    _settle();
    unawaited(ref.read(restAlertsProvider).cancel());
  }

  /// The rest ran out with the training page open, so there is no over-rest.
  /// "Rest over" still rings.
  void endInView() => _settle();

  /// The session is deleted: nothing to add the rest to.
  void discard() {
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

  /// With the screen off or another app open the rest goes on as over-rest.
  static bool get _inFront => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    _ => false,
  };

  void _sync(RestState? state) {
    if (state == null || state.remaining(_now) == Duration.zero) {
      _ticker?.cancel();
      _ticker = null;
      if (state != null && _running) HapticFeedback.heavyImpact();
      _running = false;
      if (state != null && _inFront) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.read(restTimerProvider.notifier).endInView();
        });
      }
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
