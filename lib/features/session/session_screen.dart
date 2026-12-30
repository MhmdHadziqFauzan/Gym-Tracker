import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/celebration.dart';
import '../../app/widgets/day_icon.dart';
import '../../app/widgets/exercise_motion.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/rolling_number.dart';
import '../../app/widgets/stepper.dart';
import '../../app/widgets/swipe_to_confirm.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/program.dart';
import '../../domain/session.dart';
import '../../src/rust/api/model.dart' as core;
import '../../src/rust/api/session.dart' as picker;
import 'add_exercise_sheet.dart';
import 'equipment_intro.dart';
import 'exercise_stage.dart';
import 'rest_focus.dart';
import 'pause_cover.dart';
import 'rest_access_sheet.dart';
import 'rest_timer.dart';
import 'session_logic.dart';
import 'session_recap.dart';
import 'time_split_card.dart';
import 'workout_clock.dart';

/// Training session, full screen:
/// start slider (best machines to open with) → equipment (intro animation,
/// exercise options, inputs, swipe) → the slider again for the next one →
/// treadmill → summary. "Choose another machine" and the change button on the
/// equipment page open the picker with every machine. Back on the equipment
/// page goes home, and the session opens there again (owner, 2026-12-29).
/// A rest timer runs between sets.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key});

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

enum _Stage { start, picker, equipment, cardio, summary }

bool _finishedStatus(core.ChoiceStatus s) =>
    s == core.ChoiceStatus.done || s == core.ChoiceStatus.skipped;

class _SessionScreenState extends ConsumerState<SessionScreen> {
  String? _equipmentId;
  bool _cardioDone = false;
  bool _finished = false;

  /// Show every equipment instead of the start slider.
  bool _allEquipment = false;

  /// The picker is open to leave a machine that is not finished.
  bool _changing = false;

  /// Back on the same machine after [_changing]: no intro again.
  bool _sameMachine = false;

  // Local overlays on Firestore, so the UI moves on at once even before the
  // local snapshot arrives.
  final _doneLocal = <String>{};
  final _undoneLocal = <String>{};
  final _skipLocal = <String, bool>{};
  final _swapLocal = <String, String?>{};

  /// Added exercises; `null` = taken out again.
  final _extrasLocal = <String, ProgramExercise?>{};

  static const _screen = MethodChannel('gymtracker/screen');

  Future<void> _keepScreenOn(bool on) async {
    try {
      await _screen.invokeMethod<void>('keepOn', on);
    } on Object {
      // Only a convenience: tests and other platforms have no channel.
    }
  }

  @override
  void initState() {
    super.initState();
    if (ref.read(userSettingsProvider).value?.keepScreenOn ?? true) {
      _keepScreenOn(true);
    }
    _explainPopUp();
    // In here is training: every rest stops (owner, 2026-12-30).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(restTimerProvider.notifier).stop();
    });
    _lifecycle = AppLifecycleListener(onResume: _backInFront);
  }

  late final AppLifecycleListener _lifecycle;

  /// Back from another app or the lock screen. A look at the time left does
  /// not end the rest; once it is over, training starts.
  void _backInFront() {
    final rest = ref.read(restTimerProvider);
    if (rest == null) return;
    if (rest.overtime(ref.read(clockProvider)()) > Duration.zero) {
      ref.read(restTimerProvider.notifier).stop();
    }
  }

  /// Once per install: "Rest over" on top of other apps needs permission.
  Future<void> _explainPopUp() async {
    final session = ref.read(todaySessionProvider);
    if (session == null || session.isFinished) return;
    if (await ref.read(restAlertsProvider).firstAsk() && mounted) {
      await showRestAccessSheet(context);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _keepScreenOn(false);
    super.dispose();
  }

  String? get _uid => ref.read(uidProvider);
  String get _sessionId => ref.read(todaySessionIdProvider);

  // ------------------------------------------------------------- state ----

  Map<String, String> _swaps(SessionInfo? session) {
    final swaps = {...?session?.swaps};
    for (final e in _swapLocal.entries) {
      final to = e.value;
      to == null ? swaps.remove(e.key) : swaps[e.key] = to;
    }
    return swaps;
  }

  List<ProgramExercise> _extras(SessionInfo? session) => [
    for (final e in session?.extras ?? const <ProgramExercise>[])
      if (!_extrasLocal.containsKey(e.exerciseCode) ||
          _extrasLocal[e.exerciseCode] != null)
        e,
    for (final e in _extrasLocal.values)
      if (e != null &&
          !(session?.extras ?? const <ProgramExercise>[]).any(
            (x) => x.exerciseCode == e.exerciseCode,
          ))
        e,
  ];

  Set<String> _skipped(SessionInfo? session) {
    final skipped = {...?session?.skipped};
    for (final e in _skipLocal.entries) {
      e.value ? skipped.add(e.key) : skipped.remove(e.key);
    }
    return skipped;
  }

  Set<String> _done() => {
    ...ref.read(todayDoneCodesProvider),
    ..._doneLocal,
  }.difference(_undoneLocal);

  int _restFor(ProgramExercise target) =>
      (ref.read(userSettingsProvider).value ?? const UserSettings()).restFor(
        target.restSeconds,
      );

  // ----------------------------------------------------------- actions ----

  /// Opens a machine and remembers it, so "Continue workout" returns to it.
  void _setMachine(String id) {
    final uid = _uid;
    final before =
        _equipmentId ?? ref.read(todaySessionProvider)?.currentEquipment;
    if (uid != null && id != before) {
      ref
          .read(sessionRepositoryProvider)
          .setCurrentEquipment(uid, _sessionId, id);
    }
    setState(() {
      _sameMachine = _changing && id == before;
      _equipmentId = id;
      _allEquipment = false;
      _changing = false;
    });
  }

  /// From the picker back to the machine, or else to the slider.
  void _leavePicker() => setState(() {
    _sameMachine = _changing;
    _allEquipment = false;
    _changing = false;
  });

  void _onLogged(StageExercise item, List<SetEntry> sets, int openAfter) {
    final uid = _uid;
    if (uid == null) return;
    final now = ref.read(clockProvider)();
    final code = item.exercise.code;
    ref
        .read(sessionRepositoryProvider)
        .logExercise(
          uid,
          sessionId: _sessionId,
          date: formatIsoDate(now),
          exerciseCode: code,
          sets: sets,
          now: now,
        );
    setState(() {
      _doneLocal.add(code);
      _undoneLocal.remove(code);
    });
    void saved() => _snack(
      '${item.exercise.name} saved (${plural(sets.length, 'set')})',
      lifted: true,
      action: SnackBarAction(
        label: 'UNDO',
        onPressed: () {
          if (mounted) _undo(item, [for (var i = 1; i <= sets.length; i++) i]);
        },
      ),
    );
    if (openAfter == 0) return saved();
    // The full-screen rest covers the snack bar, so UNDO waits for it.
    _rest(item, next: 'next machine').then((_) {
      if (mounted) saved();
    });
  }

  /// Starts the rest and shows it full screen; done when that closes.
  Future<void> _rest(StageExercise item, {required String next}) async {
    final seconds = _restFor(item.target);
    if (seconds <= 0) return;
    ref.read(restTimerProvider.notifier).start(seconds, next: next);
    await showRestFocus(context);
  }

  /// Deletes the logged sets of [item]; it can be done again.
  void _undo(StageExercise item, Iterable<int> setNumbers) {
    final uid = _uid;
    if (uid == null) return;
    final code = item.exercise.code;
    ref
        .read(sessionRepositoryProvider)
        .deleteExercise(
          uid,
          sessionId: _sessionId,
          exerciseCode: code,
          setNumbers: setNumbers,
        );
    ref.read(restTimerProvider.notifier).stop();
    HapticFeedback.mediumImpact();
    setState(() {
      _doneLocal.remove(code);
      _undoneLocal.add(code);
    });
    _setMachine(item.exercise.equipmentId);
  }

  Future<void> _reopen(StageExercise item) async {
    final code = item.exercise.code;
    final logged = [
      for (final s in ref.read(todaySetsProvider))
        if (s.exerciseCode == code) s.setNumber,
    ];
    final ok = await _ask(
      title: 'Undo ${item.exercise.name}?',
      body:
          'The ${plural(logged.isEmpty ? item.target.sets : logged.length, 'set')} '
          'logged today are deleted, so you can do this exercise again.',
      yes: 'Undo log',
    );
    if (!ok) return;
    // Every possible set number, so nothing is left behind.
    final upTo = math.max(item.target.sets, logged.fold(0, math.max)) + 1;
    _undo(item, [for (var i = 1; i <= upTo; i++) i]);
  }

  void _setSkipped(List<String> codes, {required bool skipped}) {
    final uid = _uid;
    if (uid == null || codes.isEmpty) return;
    ref
        .read(sessionRepositoryProvider)
        .setSkipped(uid, _sessionId, codes, skipped: skipped);
    setState(() {
      for (final c in codes) {
        _skipLocal[c] = skipped;
      }
    });
  }

  /// "Tambah latihan" (owner, 2026-12-24): any lifting exercise from the
  /// catalog, for this session only. Its equipment opens right away.
  Future<void> _addExercise(Catalog catalog, List<PlanEntry> plan) async {
    final exercise = await showAddExerciseSheet(
      context,
      groups: addableExercises(catalog, plan),
    );
    final uid = _uid;
    if (exercise == null || uid == null || !mounted) return;
    final target = extraTarget(
      exercise,
      ref.read(programProvider).value?.days ?? const [],
    );
    ref
        .read(sessionRepositoryProvider)
        .addExtra(uid, _sessionId, target, ref.read(clockProvider)());
    HapticFeedback.selectionClick();
    setState(() => _extrasLocal[exercise.code] = target);
    _setMachine(exercise.equipmentId);
    _snack('${exercise.name} added (${target.targetLabel})');
  }

  /// "Lewati" on an added exercise takes it out of the session instead of
  /// counting it as skipped.
  void _removeExtra(StageExercise item) {
    final uid = _uid;
    if (uid == null) return;
    final target = item.entry.target;
    ref
        .read(sessionRepositoryProvider)
        .removeExtra(uid, _sessionId, target.exerciseCode);
    setState(() => _extrasLocal[target.exerciseCode] = null);
    _snack(
      '${item.exercise.name} removed from session',
      action: SnackBarAction(
        label: 'UNDO',
        onPressed: () {
          if (!mounted) return;
          ref
              .read(sessionRepositoryProvider)
              .addExtra(uid, _sessionId, target, ref.read(clockProvider)());
          setState(() => _extrasLocal[target.exerciseCode] = target);
          _setMachine(item.exercise.equipmentId);
        },
      ),
    );
  }

  void _skip(StageExercise item) {
    if (item.entry.isExtra) return _removeExtra(item);
    _setSkipped([item.exercise.code], skipped: true);
    _snack(
      '${item.exercise.name} skipped',
      lifted: true,
      action: SnackBarAction(
        label: 'UNDO',
        onPressed: () {
          if (mounted) _unskip(item);
        },
      ),
    );
  }

  void _unskip(StageExercise item) {
    _setSkipped([item.exercise.code], skipped: false);
    _setMachine(item.exercise.equipmentId);
  }

  void _swap(StageExercise item, String? code) {
    final uid = _uid;
    if (uid == null) return;
    ref
        .read(sessionRepositoryProvider)
        .setSwap(uid, _sessionId, item.entry.programCode, code);
    setState(() => _swapLocal[item.entry.programCode] = code);
  }

  void _onSetDone(StageExercise item, int setNumber, int totalSets) {
    if (setNumber >= totalSets) return;
    _rest(item, next: 'set ${setNumber + 1} ${item.exercise.name}');
  }

  /// Skips every open exercise (owner, 2026-12-24: "lompat ke treadmill").
  Future<void> _jumpToCardio(List<String> open) async {
    final ok = await _ask(
      title: 'Go straight to the treadmill?',
      body:
          '${plural(open.length, 'exercise')} not done yet will be marked skipped. '
          'Sets you already logged stay saved.',
      yes: 'To treadmill',
    );
    if (!ok) return;
    _setSkipped(open, skipped: true);
  }

  Future<void> _confirmFinish(List<String> open) async {
    final ok = await _ask(
      title: 'Finish session?',
      body: open.isEmpty
          ? 'Today\'s session will be marked done.'
          : '${plural(open.length, 'exercise')} not logged yet will be marked skipped. '
                'Sets you already logged stay saved.',
      yes: 'Finish',
    );
    if (!ok) return;
    _setSkipped(open, skipped: true);
    _finish();
  }

  void _finish() {
    final uid = _uid;
    if (uid != null && !_finished) {
      final now = ref.read(clockProvider)();
      final session = ref.read(todaySessionProvider);
      final repo = ref.read(sessionRepositoryProvider);
      if (session != null && session.isPaused) {
        // The running pause is no workout time either.
        repo.resumeSession(
          uid,
          _sessionId,
          pausedSeconds: session.pausedSecondsAt(now),
        );
      }
      repo.finishSession(uid, _sessionId, now);
    }
    ref.read(restTimerProvider.notifier).stop();
    HapticFeedback.mediumImpact();
    setState(() => _finished = true);
  }

  void _close() {
    // UNDO only works in here.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.today);
    }
  }

  Future<bool> _ask({
    required String title,
    required String body,
    required String yes,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  /// [lifted]: above the main button of the slider, which comes next.
  void _snack(String message, {SnackBarAction? action, bool lifted = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: action,
          behavior: lifted ? SnackBarBehavior.floating : null,
          margin: lifted ? const EdgeInsets.fromLTRB(16, 0, 16, 96) : null,
          duration: const Duration(seconds: 6),
          // With an action the snackbar would stay until tapped and cover
          // the bottom buttons.
          persist: false,
        ),
      );
  }

  // ------------------------------------------------------------- build ----

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(sessionDayProvider);
    final catalog = ref.watch(catalogProvider).value;
    final session = ref.watch(todaySessionProvider);
    ref.watch(todayDoneCodesProvider);

    if (day == null || catalog == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final plan = effectivePlan(day, _swaps(session), _extras(session));
    final done = _done();
    final skipped = _skipped(session);
    final choices = picker.sessionChoices(
      plan: planItems(plan, catalog),
      doneCodes: done.toList(),
      skippedCodes: skipped.toList(),
    );
    final open = [
      for (final e in choices.equipment)
        for (final x in e.exercises)
          if (!_finishedStatus(x.status)) x.exerciseCode,
    ];
    final allDone = open.isEmpty;
    final current = choices.equipment
        .where(
          (e) => e.equipmentId == (_equipmentId ?? session?.currentEquipment),
        )
        .firstOrNull;
    // Leave the equipment once everything on it is done or skipped.
    final stay =
        current != null &&
        current.exercises.any(
          (x) =>
              x.status == core.ChoiceStatus.recommended ||
              x.status == core.ChoiceStatus.available,
        );
    final fresh = choices.equipment.every(
      (e) => e.exercises.every((x) => !_finishedStatus(x.status)),
    );

    final stage = _finished || (session?.isFinished ?? false)
        ? _Stage.summary
        : allDone && day.treadmill != null && !_cardioDone
        ? _Stage.cardio
        : allDone
        ? _Stage.summary
        : stay && !_changing
        ? _Stage.equipment
        : _allEquipment || _changing
        ? _Stage.picker
        : _Stage.start;

    // Nothing left to rest for.
    if (allDone && ref.watch(restTimerProvider) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(restTimerProvider.notifier).stop();
      });
    }

    if (stage == _Stage.summary &&
        !_finished &&
        !(session?.isFinished ?? false)) {
      // Every exercise is done and there is no treadmill step left.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_finished) _finish();
      });
    }

    StageExercise stageExercise(core.ExerciseChoice x) {
      final entry = plan.firstWhere((p) => p.code == x.exerciseCode);
      return StageExercise(
        exercise: catalog.exerciseByCode(x.exerciseCode)!,
        entry: entry,
        status: x.status,
        swapOptions: swapOptions(entry, plan, catalog),
      );
    }

    void showEquipment(core.EquipmentChoice choice) => _equipmentSheet(
      catalog.equipmentById(choice.equipmentId)!,
      [for (final x in choice.exercises) stageExercise(x)],
    );

    final Widget child = switch (stage) {
      _Stage.start => _StartSlider(
        key: ValueKey(fresh ? 'start' : 'next'),
        fresh: fresh,
        day: day,
        catalog: catalog,
        choices: choices,
        onPick: _setMachine,
        onShowAll: () => setState(() => _allEquipment = true),
        onClose: _close,
      ),
      _Stage.picker => _Picker(
        key: const ValueKey('picker'),
        day: day,
        catalog: catalog,
        choices: choices,
        fresh: fresh,
        current: stay ? current.equipmentId : null,
        onPick: _setMachine,
        onFinishedTap: showEquipment,
        onBack: _leavePicker,
        onFinish: () => _confirmFinish(open),
        onCardio: day.treadmill == null ? null : () => _jumpToCardio(open),
        onAdd: () => _addExercise(catalog, plan),
      ),
      _Stage.equipment => ExerciseStage(
        key: ValueKey('equipment-${current!.equipmentId}'),
        equipment: catalog.equipmentById(current.equipmentId)!,
        exercises: [for (final x in current.exercises) stageExercise(x)],
        onLogged: (item, sets) => _onLogged(
          item,
          sets,
          open.where((c) => c != item.exercise.code).length,
        ),
        onSetDone: _onSetDone,
        onReopen: _reopen,
        onSkip: _skip,
        onUnskip: _unskip,
        onSwap: _swap,
        onBack: _close,
        onChangeMachine: () {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          setState(() => _changing = true);
        },
        resumed: _equipmentId == null || _sameMachine,
      ),
      _Stage.cardio => _CardioStage(
        key: const ValueKey('cardio'),
        plan: day.treadmill!,
        catalog: catalog,
        // After the last exercise: room for one more (owner, 2026-12-24).
        onAddExercise: plan.isEmpty ? null : () => _addExercise(catalog, plan),
        onDone: (code, minutes, incline, speed) {
          final uid = _uid;
          if (uid != null) {
            ref
                .read(sessionRepositoryProvider)
                .logCardio(
                  uid,
                  sessionId: _sessionId,
                  date: _sessionId,
                  exerciseCode: code,
                  minutes: minutes,
                  incline: incline,
                  speedKmh: speed,
                );
          }
          _cardioDone = true;
          _finish();
        },
        onSkip: () {
          _cardioDone = true;
          _finish();
        },
        onBack: _close,
      ),
      _Stage.summary => _Summary(
        key: const ValueKey('summary'),
        day: day,
        session: session,
        skipped: skipped.length,
        onClose: _close,
      ),
    };

    return PopScope(
      // Everything but the picker goes home, also the pause page.
      canPop: stage != _Stage.picker || (session?.isPaused ?? false),
      onPopInvokedWithResult: (didPop, _) => didPop
          ? ScaffoldMessenger.of(context).hideCurrentSnackBar()
          : _leavePicker(),
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: PauseCover(
            child: Column(
              children: [
                if (stage != _Stage.summary) const RestBanner(),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Motion.slow,
                    switchInCurve: Motion.curve,
                    switchOutCurve: Motion.curve,
                    transitionBuilder: (child, a) =>
                        _FocusTransition(animation: a, child: child),
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Done or skipped equipment: undo a logged exercise or bring a skipped one
  /// back.
  Future<void> _equipmentSheet(
    Equipment equipment,
    List<StageExercise> items,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceAlt,
      showDragHandle: true,
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: SvgPicture.asset(equipment.artAsset),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(equipment.name, style: text.titleLarge)),
                ],
              ),
              const SizedBox(height: 8),
              for (final item in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${item.exercise.code} · ${item.exercise.name}'),
                  subtitle: Text(switch (item.status) {
                    core.ChoiceStatus.done => 'Done',
                    core.ChoiceStatus.skipped => 'Skipped',
                    _ => 'Not done yet',
                  }),
                  trailing: switch (item.status) {
                    core.ChoiceStatus.done => TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _reopen(item);
                      },
                      child: const Text('Undo'),
                    ),
                    core.ChoiceStatus.skipped => TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _unskip(item);
                      },
                      child: const Text('Do it again'),
                    ),
                    _ => null,
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Pages come into focus: they fade in while a blur and a small zoom clear.
class _FocusTransition extends AnimatedWidget {
  const _FocusTransition({
    required Animation<double> animation,
    required this.child,
  }) : super(listenable: animation);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = (listenable as Animation<double>).value.clamp(0.0, 1.0);
    final still = t == 1 || Motion.reduced(context);
    final blur = still ? 0.0 : 9 * (1 - t);
    return Opacity(
      opacity: t,
      child: Transform.scale(
        scale: still ? 1 : 0.94 + 0.06 * t,
        child: ImageFiltered(
          enabled: blur > 0.1,
          imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: child,
        ),
      ),
    );
  }
}

/// Header shared by the start slider and the picker: close (or back), day
/// title, progress ring.
class _SessionHeader extends StatelessWidget {
  const _SessionHeader({
    required this.day,
    required this.choices,
    required this.onClose,
    this.back = false,
  });

  final ProgramDay day;
  final core.SessionChoices choices;
  final VoidCallback onClose;

  /// One step back instead of closing the session.
  final bool back;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // The treadmill counts as the last step (owner, 2026-12-24: 5 + 1 = 6).
    // This header is shown before it, so it is never done here.
    final total =
        choices.equipment.fold(0, (n, e) => n + e.exercises.length) +
        (day.treadmill != null ? 1 : 0);
    final doneCount = choices.equipment.fold(
      0,
      (n, e) => n + e.exercises.where((x) => _finishedStatus(x.status)).length,
    );
    final kind = day.kind;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: onClose,
            tooltip: back ? 'Back' : 'Close',
            icon: Icon(back ? Icons.arrow_back_rounded : Icons.close_rounded),
          ),
          if (kind != null) ...[
            DayIcon(kind: kind, size: 26),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(day.title, style: text.titleLarge),
                Text(
                  day.treadmill != null
                      ? '$doneCount of $total steps'
                      : '$doneCount of $total exercises',
                  style: text.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const WorkoutClock(),
          const SizedBox(width: 8),
          ProgressRing(
            value: total == 0 ? 0 : doneCount / total,
            size: 48,
            stroke: 5,
            child: Text(
              '${total == 0 ? 0 : (doneCount * 100 / total).round()}%',
              style: text.labelSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.hint);

  final String hint;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.bolt_rounded, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.normal,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, ?current],
                ),
                child: Text(hint, key: ValueKey(hint), style: text.bodyMedium),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The next equipment as a card slider (Rust `start_equipment`). The first
/// time: the 3 best machines to open with. After that (owner, 2026-12-29):
/// the recommended one, another good one, and "Choose another machine". Only
/// a suggestion: the picker lists the rest, and none is locked.
class _StartSlider extends StatefulWidget {
  const _StartSlider({
    super.key,
    required this.fresh,
    required this.day,
    required this.catalog,
    required this.choices,
    required this.onPick,
    required this.onShowAll,
    required this.onClose,
  });

  /// Nothing done or skipped yet.
  final bool fresh;
  final ProgramDay day;
  final Catalog catalog;
  final core.SessionChoices choices;
  final ValueChanged<String> onPick;
  final VoidCallback onShowAll;
  final VoidCallback onClose;

  @override
  State<_StartSlider> createState() => _StartSliderState();
}

class _StartSliderState extends State<_StartSlider> {
  final _pages = PageController(viewportFraction: 0.8);
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  List<core.EquipmentChoice> get _cards => [
    for (final id in widget.choices.startEquipment.take(widget.fresh ? 3 : 2))
      ?widget.choices.equipment.where((e) => e.equipmentId == id).firstOrNull,
  ];

  void _pick(core.EquipmentChoice choice) {
    HapticFeedback.selectionClick();
    widget.onPick(choice.equipmentId);
  }

  void _showAll() {
    HapticFeedback.selectionClick();
    widget.onShowAll();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cards = _cards;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final fresh = widget.fresh;
    // The last card opens the picker.
    final count = cards.length + (fresh ? 0 : 1);
    final page = math.min(_page, count - 1);
    final current = page < cards.length ? cards[page] : null;
    final currentName = current == null
        ? ''
        : widget.catalog.equipmentById(current.equipmentId)?.name ?? '';
    final shown = {for (final c in cards) c.equipmentId};
    final others = [
      for (final e in widget.choices.equipment)
        if (!shown.contains(e.equipmentId) && !_finishedStatus(e.status))
          widget.catalog.equipmentById(e.equipmentId)!,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SessionHeader(
          day: widget.day,
          choices: widget.choices,
          onClose: widget.onClose,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: _Hint(widget.choices.hint),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 2),
          child: Text(
            fresh ? 'Which machine first?' : 'Which machine next?',
            style: text.headlineSmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            fresh
                ? 'Our top picks. Any other machine is fine too.'
                : 'Nice work. Swipe to see your options.',
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            itemCount: count,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) => AnimatedBuilder(
              animation: _pages,
              builder: (context, child) {
                final page = _pages.hasClients && _pages.position.haveDimensions
                    ? _pages.page ?? 0
                    : 0.0;
                final t = (1 - (page - i).abs()).clamp(0.0, 1.0);
                return Transform.scale(scale: 0.9 + 0.1 * t, child: child);
              },
              child: FadeSlideIn.spring(
                index: i,
                child: i == cards.length
                    ? _OtherCard(others: others, onTap: _showAll)
                    : _StartCard(
                        choice: cards[i],
                        catalog: widget.catalog,
                        fresh: fresh,
                        pages: _pages,
                        page: i,
                        onTap: () => _pick(cards[i]),
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: Motion.normal,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == page ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == page ? AppColors.primary : AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: current == null ? _showAll : () => _pick(current),
              icon: Icon(
                current == null
                    ? Icons.grid_view_rounded
                    : Icons.play_arrow_rounded,
                size: 26,
              ),
              label: Text(
                current == null
                    ? 'See all machines'
                    : fresh
                    ? 'Start at $currentName'
                    : 'Go to $currentName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        if (fresh)
          Center(
            child: TextButton(
              onPressed: _showAll,
              child: const Text('See all machines'),
            ),
          ),
        SizedBox(height: (fresh ? 8 : 16) + bottom),
      ],
    );
  }
}

/// Moves the art a little slower than its card while swiping.
class _Parallax extends AnimatedWidget {
  const _Parallax({
    required PageController pages,
    required this.page,
    required this.child,
  }) : super(listenable: pages);

  final int page;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pages = listenable as PageController;
    final at = pages.hasClients && pages.position.haveDimensions
        ? pages.page ?? 0
        : 0.0;
    final away = Motion.reduced(context) ? 0.0 : (page - at).clamp(-1.0, 1.0);
    return Transform.translate(offset: Offset(44 * away, 0), child: child);
  }
}

/// Last card after the first machine: opens the picker.
class _OtherCard extends StatelessWidget {
  const _OtherCard({required this.others, required this.onTap});

  /// Open machines that have no card of their own.
  final List<Equipment> others;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = Text(
      'Choose another machine',
      style: text.headlineSmall,
      maxLines: 2,
    );
    return Pressable(
      onTap: onTap,
      semanticLabel: 'Choose another machine',
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.border),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxHeight < 190) {
              return Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: name),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Tag('YOUR CALL', icon: Icons.grid_view_rounded),
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: 176,
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final e in others.take(3))
                              _tile(SvgPicture.asset(e.artAsset)),
                            _tile(
                              const Icon(
                                Icons.add_rounded,
                                size: 34,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                name,
                const SizedBox(height: 4),
                Text(
                  others.isEmpty
                      ? 'Or add an exercise, or finish here'
                      : '${others.length} more today, or add an exercise',
                  maxLines: 2,
                  style: text.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tile(Widget child) => Container(
    width: 82,
    height: 82,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Center(child: child),
  );
}

class _StartCard extends StatelessWidget {
  const _StartCard({
    required this.choice,
    required this.catalog,
    required this.fresh,
    required this.pages,
    required this.page,
    required this.onTap,
  });

  final core.EquipmentChoice choice;
  final Catalog catalog;
  final bool fresh;
  final PageController pages;
  final int page;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final equipment = catalog.equipmentById(choice.equipmentId)!;
    final recommended = choice.status == core.ChoiceStatus.recommended;

    return Pressable(
      onTap: onTap,
      semanticLabel: '${equipment.name}, ${_statusLabel(choice.status)}',
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: recommended ? AppColors.primary : AppColors.border,
            width: recommended ? 1.5 : 1,
          ),
          boxShadow: recommended
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.18),
                    blurRadius: 30,
                  ),
                ]
              : null,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tag = recommended
                ? Tag.primary(_topTag(fresh), icon: Icons.star_rounded)
                : const Tag('ALSO GOOD', icon: Icons.check_rounded);
            final name = Text(
              equipment.name,
              style: text.headlineSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
            // Large text on a short screen: only the tag and the name.
            if (constraints.maxHeight < 190) {
              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [tag, const SizedBox(height: 6), name],
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tag,
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: _Parallax(
                        pages: pages,
                        page: page,
                        child: SvgPicture.asset(equipment.artAsset),
                      ),
                    ),
                  ),
                ),
                name,
                const SizedBox(height: 4),
                for (final x in choice.exercises.take(3))
                  Text(
                    '${x.exerciseCode} · '
                    '${catalog.exerciseByCode(x.exerciseCode)?.name ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

String _topTag(bool fresh) => fresh ? 'START HERE' : 'BEST NEXT';

String _statusLabel(core.ChoiceStatus status) => switch (status) {
  core.ChoiceStatus.recommended => 'recommended',
  core.ChoiceStatus.available => 'available',
  core.ChoiceStatus.done => 'done',
  core.ChoiceStatus.skipped => 'skipped',
};

/// Every machine of today, compact. The Rust core decides what is recommended.
/// Also opens from a machine that is taken ([current]).
class _Picker extends StatelessWidget {
  const _Picker({
    super.key,
    required this.day,
    required this.catalog,
    required this.choices,
    required this.fresh,
    required this.current,
    required this.onPick,
    required this.onFinishedTap,
    required this.onBack,
    required this.onFinish,
    required this.onCardio,
    required this.onAdd,
  });

  final ProgramDay day;
  final Catalog catalog;
  final core.SessionChoices choices;
  final bool fresh;

  /// The machine to change; `null` when none is open.
  final String? current;
  final ValueChanged<String> onPick;

  /// A done or skipped equipment was tapped.
  final ValueChanged<core.EquipmentChoice> onFinishedTap;
  final VoidCallback onBack;
  final VoidCallback onFinish;

  /// Jump straight to the treadmill; `null` without a treadmill step.
  final VoidCallback? onCardio;

  /// "Tambah gerakan": an exercise outside today's program.
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SessionHeader(day: day, choices: choices, onClose: onBack, back: true),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                current == null ? 'Pick a machine' : 'Change machine',
                style: text.titleLarge,
              ),
              Text(
                current == null
                    ? 'Any order you like.'
                    : 'Machine taken? What you filled in is kept.',
                style: text.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              // Room for larger text.
              mainAxisExtent: 96 + MediaQuery.textScalerOf(context).scale(56),
            ),
            itemCount: choices.equipment.length + 1,
            itemBuilder: (context, i) {
              if (i == choices.equipment.length) {
                return FadeSlideIn.spring(
                  index: i,
                  child: _AddCard(onTap: onAdd),
                );
              }
              final choice = choices.equipment[i];
              return FadeSlideIn.spring(
                index: i,
                child: _EquipmentCard(
                  choice: choice,
                  fresh: fresh,
                  current: choice.equipmentId == current,
                  catalog: catalog,
                  onTap: () => switch (choice.status) {
                    core.ChoiceStatus.done ||
                    core.ChoiceStatus.skipped => onFinishedTap(choice),
                    _ => onPick(choice.equipmentId),
                  },
                ),
              );
            },
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 12 + bottom),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onFinish,
                  child: const Text('Finish'),
                ),
              ),
              if (onCardio != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: onCardio,
                    icon: const Icon(Icons.directions_walk_rounded),
                    label: const Text('To treadmill'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _EquipmentCard extends StatelessWidget {
  const _EquipmentCard({
    required this.choice,
    required this.fresh,
    required this.current,
    required this.catalog,
    required this.onTap,
  });

  final core.EquipmentChoice choice;
  final bool fresh;

  /// The machine the user is on.
  final bool current;
  final Catalog catalog;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final equipment = catalog.equipmentById(choice.equipmentId)!;
    final status = choice.status;
    final recommended = status == core.ChoiceStatus.recommended;
    final muted = _finishedStatus(status);
    final names = [
      for (final x in choice.exercises)
        catalog.exerciseByCode(x.exerciseCode)?.name ?? x.exerciseCode,
    ];

    return Pressable(
      onTap: onTap,
      semanticLabel: '${equipment.name}, ${_statusLabel(status)}',
      child: AnimatedContainer(
        duration: Motion.normal,
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(
            color: recommended ? AppColors.primary : AppColors.border,
            width: recommended ? 1.5 : 1,
          ),
          boxShadow: recommended
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    blurRadius: 24,
                  ),
                ]
              : null,
        ),
        padding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            AnimatedOpacity(
              duration: Motion.normal,
              opacity: muted ? 0.4 : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),
                  Expanded(
                    child: Center(child: SvgPicture.asset(equipment.artAsset)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    equipment.name,
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    names.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              child: switch (status) {
                _ when current => const Tag(
                  'YOU ARE HERE',
                  icon: Icons.place_rounded,
                ),
                core.ChoiceStatus.recommended => Tag.primary(
                  _topTag(fresh),
                  icon: Icons.star_rounded,
                ),
                core.ChoiceStatus.done => const Tag(
                  'DONE',
                  icon: Icons.check_rounded,
                ),
                core.ChoiceStatus.skipped => const Tag(
                  'SKIPPED',
                  icon: Icons.redo_rounded,
                ),
                core.ChoiceStatus.available => Tag(
                  plural(
                    choice.exercises
                        .where((x) => !_finishedStatus(x.status))
                        .length,
                    'EXERCISE',
                  ),
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Last card of the equipment grid: add an exercise outside the program.
class _AddCard extends StatelessWidget {
  const _AddCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      semanticLabel: 'Add exercise',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.45)),
          color: AppColors.primary.withValues(alpha: 0.05),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 24,
                  color: AppColors.onPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Add exercise',
                textAlign: TextAlign.center,
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              // Gives way first with large text.
              Flexible(
                child: Text(
                  'Outside your program, just for today',
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.fade,
                  style: text.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown before the treadmill once every exercise is handled.
class _MoreBanner extends StatelessWidget {
  const _MoreBanner({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            size: 20,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'All exercises done. Still got energy?',
              style: text.bodyMedium,
            ),
          ),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add'),
          ),
        ],
      ),
    );
  }
}

class _CardioStage extends StatefulWidget {
  const _CardioStage({
    super.key,
    required this.plan,
    required this.catalog,
    required this.onDone,
    required this.onSkip,
    required this.onBack,
    this.onAddExercise,
  });

  final TreadmillPlan plan;
  final Catalog catalog;
  final void Function(String code, int minutes, double? incline, double? speed)
  onDone;
  final VoidCallback onSkip;
  final VoidCallback onBack;

  /// "Tambah gerakan" before the treadmill; `null` on a treadmill-only day.
  final VoidCallback? onAddExercise;

  @override
  State<_CardioStage> createState() => _CardioStageState();
}

class _CardioStageState extends State<_CardioStage> {
  /// Treadmill variation (M4): Incline / Easy / Interval walk.
  late String _code = widget.plan.exerciseCode;
  late int _minutes = widget.plan.minutes;
  late double _incline = widget.plan.incline ?? 0;
  late double _speed = widget.plan.speedKmh ?? 3.5;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final exercise = widget.catalog.exerciseByCode(_code)!;
    final equipment = widget.catalog.equipmentById(exercise.equipmentId)!;
    final variations = [
      for (final e in widget.catalog.exercises)
        if (e.equipmentId == exercise.equipmentId &&
            e.kind == ExerciseKind.cardio)
          e,
    ];
    final bottom = MediaQuery.paddingOf(context).bottom;

    return EquipmentIntro(
      equipment: equipment,
      subtitle: 'Finisher: cardio',
      onBack: widget.onBack,
      trailing: const WorkoutClock(),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  if (widget.onAddExercise case final onAdd?)
                    _MoreBanner(onAdd: onAdd),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: Motion.normal,
                      child: ExerciseMotion(
                        exercise,
                        key: ValueKey(exercise.code),
                      ),
                    ),
                  ),
                  Tag.primary(exercise.code),
                  const SizedBox(height: 6),
                  Text(exercise.name, style: text.headlineSmall),
                  Text(
                    exercise.note,
                    style: text.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  if (variations.length > 1) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final v in variations)
                          ChoiceChip(
                            label: Text(v.name.split(' / ').first),
                            selected: v.code == _code,
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              setState(() => _code = v.code);
                            },
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 12 + bottom),
            decoration: const BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueStepper(
                  value: '$_minutes',
                  unit: 'min',
                  semanticLabel: 'duration',
                  onMinus: _minutes > 5
                      ? () => setState(() => _minutes -= 5)
                      : null,
                  onPlus: () => setState(() => _minutes += 5),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ValueStepper(
                        large: false,
                        value: formatNumber(_incline),
                        unit: 'incline',
                        semanticLabel: 'incline',
                        onMinus: _incline > 0
                            ? () => setState(() => _incline -= 0.5)
                            : null,
                        onPlus: () => setState(() => _incline += 0.5),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ValueStepper(
                        large: false,
                        value: formatNumber(_speed),
                        unit: 'km/h',
                        semanticLabel: 'speed',
                        onMinus: _speed > 0.5
                            ? () => setState(
                                () =>
                                    _speed = ((_speed - 0.1) * 10).round() / 10,
                              )
                            : null,
                        onPlus: () => setState(
                          () => _speed = ((_speed + 0.1) * 10).round() / 10,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '≈ ${formatNumber(_speed * _minutes / 60, maxDecimals: 1)} km'
                  ' at this speed',
                  style: text.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                SwipeToConfirm(
                  label: 'Slide to save treadmill',
                  onConfirmed: () =>
                      widget.onDone(_code, _minutes, _incline, _speed),
                ),
                TextButton(
                  onPressed: widget.onSkip,
                  child: const Text('Skip treadmill today'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Summary extends ConsumerWidget {
  const _Summary({
    super.key,
    required this.day,
    required this.session,
    required this.skipped,
    required this.onClose,
  });

  final ProgramDay day;
  final SessionInfo? session;
  final int skipped;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final id = ref.watch(todaySessionIdProvider);
    final sets = ref.watch(todaySetsProvider);
    final report = SessionReport(
      session ??
          SessionInfo(id: id, date: id, dayId: day.dayId, title: day.title),
      sets,
    );
    final minutes = session?.workoutTime(ref.watch(clockProvider)())?.inMinutes;
    final time = HistoryEntry(
      report,
      ref.watch(sessionCardioProvider(id)).value ?? const [],
    ).time;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + bottom),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              children: [
                const Center(child: CelebrationCheck(diameter: 96)),
                const SizedBox(height: 4),
                FadeSlideIn(
                  index: 2,
                  child: Text(
                    'Workout complete!',
                    textAlign: TextAlign.center,
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: 6),
                FadeSlideIn(
                  index: 3,
                  child: Text(
                    '${day.title} · ${formatDayMonth(parseIsoDate(id))}',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                FadeSlideIn(
                  index: 4,
                  child: Row(
                    children: [
                      _SummaryStat(
                        value: '${report.exerciseCount}',
                        label: 'exercises',
                      ),
                      _SummaryStat(value: '${report.setCount}', label: 'sets'),
                      _SummaryStat(
                        value: formatNumber(report.volumeKg.round()),
                        label: 'kg volume',
                      ),
                      if (minutes != null)
                        _SummaryStat(value: '$minutes', label: 'minutes'),
                    ],
                  ),
                ),
                if (time != null) ...[
                  const SizedBox(height: 22),
                  FadeSlideIn(index: 5, child: TimeSplitCard(time)),
                ],
                if (skipped > 0) ...[
                  const SizedBox(height: 14),
                  FadeSlideIn(
                    index: 5,
                    child: Text(
                      '${plural(skipped, 'exercise')} skipped',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
                if (report.setCount > 0) ...[
                  const SizedBox(height: 22),
                  FadeSlideIn(
                    index: 6,
                    child: SessionRecap(
                      title: day.title,
                      report: report,
                      minutes: minutes,
                    ),
                  ),
                ],
              ],
            ),
          ),
          FadeSlideIn(
            index: 6,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onClose,
                child: const Text('Back to home'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            child: CountUp(
              double.tryParse(value.replaceAll(',', '')) ?? 0,
              format: (v) => formatNumber(v.round()),
              style: text.headlineMedium?.copyWith(color: AppColors.primary),
            ),
          ),
          Text(
            label,
            style: text.labelMedium?.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
