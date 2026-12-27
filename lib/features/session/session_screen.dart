import 'dart:math' as math;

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
import 'rest_timer.dart';
import 'session_logic.dart';
import 'session_recap.dart';

/// Training session, full screen:
/// start slider (first equipment, compound work first) → equipment (intro
/// animation, exercise options, inputs, swipe) → picker for the next free
/// equipment → treadmill → summary. A rest timer runs between sets.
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
  }

  @override
  void dispose() {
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
    if (openAfter > 0) {
      ref
          .read(restTimerProvider.notifier)
          .start(_restFor(item.target), next: 'next machine');
    }
    _snack(
      '${item.exercise.name} saved (${plural(sets.length, 'set')})',
      action: SnackBarAction(
        label: 'UNDO',
        onPressed: () =>
            _undo(item, [for (var i = 1; i <= sets.length; i++) i]),
      ),
    );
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
      _equipmentId = item.exercise.equipmentId;
    });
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
    setState(() {
      _extrasLocal[exercise.code] = target;
      _equipmentId = exercise.equipmentId;
    });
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
    setState(() {
      _extrasLocal[target.exerciseCode] = null;
      _equipmentId = null;
    });
    _snack(
      '${item.exercise.name} removed from session',
      action: SnackBarAction(
        label: 'UNDO',
        onPressed: () {
          ref
              .read(sessionRepositoryProvider)
              .addExtra(uid, _sessionId, target, ref.read(clockProvider)());
          setState(() {
            _extrasLocal[target.exerciseCode] = target;
            _equipmentId = item.exercise.equipmentId;
          });
        },
      ),
    );
  }

  void _skip(StageExercise item) {
    if (item.entry.isExtra) return _removeExtra(item);
    _setSkipped([item.exercise.code], skipped: true);
    _snack(
      '${item.exercise.name} skipped',
      action: SnackBarAction(label: 'UNDO', onPressed: () => _unskip(item)),
    );
  }

  void _unskip(StageExercise item) {
    _setSkipped([item.exercise.code], skipped: false);
    setState(() => _equipmentId = item.exercise.equipmentId);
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
    ref
        .read(restTimerProvider.notifier)
        .start(
          _restFor(item.target),
          next: 'set ${setNumber + 1} ${item.exercise.name}',
        );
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
    ref.read(restTimerProvider.notifier).stop();
    setState(() => _equipmentId = null);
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
      ref
          .read(sessionRepositoryProvider)
          .finishSession(uid, _sessionId, ref.read(clockProvider)());
    }
    ref.read(restTimerProvider.notifier).stop();
    HapticFeedback.mediumImpact();
    setState(() => _finished = true);
  }

  void _close() {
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

  void _snack(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: action,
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
        .where((e) => e.equipmentId == _equipmentId)
        .firstOrNull;
    // Leave the equipment once nothing on it can be done right now.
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
        : stay
        ? _Stage.equipment
        : allDone && day.treadmill != null && !_cardioDone
        ? _Stage.cardio
        : allDone
        ? _Stage.summary
        : fresh && !_allEquipment
        ? _Stage.start
        : _Stage.picker;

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
        key: const ValueKey('start'),
        day: day,
        catalog: catalog,
        choices: choices,
        onPick: (id) => setState(() => _equipmentId = id),
        onShowAll: () => setState(() => _allEquipment = true),
        onClose: _close,
      ),
      _Stage.picker => _Picker(
        key: const ValueKey('picker'),
        day: day,
        catalog: catalog,
        choices: choices,
        onPick: (id) => setState(() => _equipmentId = id),
        onFinishedTap: showEquipment,
        onClose: _close,
        onFinish: () => _confirmFinish(open),
        onCardio: day.treadmill == null ? null : () => _jumpToCardio(open),
        onAdd: () => _addExercise(catalog, plan),
      ),
      _Stage.equipment => ExerciseStage(
        key: ValueKey('equipment-${current!.equipmentId}'),
        equipment: catalog.equipmentById(current.equipmentId)!,
        exercises: [for (final x in current.exercises) stageExercise(x)],
        lockedHint: choices.hint,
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
        onBack: () => setState(() => _equipmentId = null),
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
      canPop: stage != _Stage.equipment,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _equipmentId = null);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (stage != _Stage.summary) const RestBanner(),
              Expanded(
                child: AnimatedSwitcher(
                  duration: Motion.slow,
                  switchInCurve: Motion.curve,
                  switchOutCurve: Motion.curve,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.98, end: 1.0).animate(a),
                      child: child,
                    ),
                  ),
                  child: child,
                ),
              ),
            ],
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
                    core.ChoiceStatus.locked => 'Later',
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

/// Header shared by the start slider and the picker: close, day title,
/// progress ring.
class _SessionHeader extends StatelessWidget {
  const _SessionHeader({
    required this.day,
    required this.choices,
    required this.onClose,
  });

  final ProgramDay day;
  final core.SessionChoices choices;
  final VoidCallback onClose;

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
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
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
          ProgressRing(
            value: total == 0 ? 0 : doneCount / total,
            size: 44,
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

/// First equipment of the session as a card slider (owner, 2026-12-23): at
/// least 3 cards, the allowed ones first (compound opening, Rust
/// `start_equipment`), topped up with locked ones.
class _StartSlider extends StatefulWidget {
  const _StartSlider({
    super.key,
    required this.day,
    required this.catalog,
    required this.choices,
    required this.onPick,
    required this.onShowAll,
    required this.onClose,
  });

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
    for (final id in widget.choices.startEquipment)
      ?widget.choices.equipment.where((e) => e.equipmentId == id).firstOrNull,
  ];

  void _pick(core.EquipmentChoice choice) {
    if (choice.status == core.ChoiceStatus.locked) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(widget.choices.hint)));
      return;
    }
    HapticFeedback.selectionClick();
    widget.onPick(choice.equipmentId);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cards = _cards;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final current = cards.isEmpty
        ? null
        : cards[_page.clamp(0, cards.length - 1)];
    final currentName = current == null
        ? ''
        : widget.catalog.equipmentById(current.equipmentId)?.name ?? '';
    final locked = current?.status == core.ChoiceStatus.locked;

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
          child: Text('Which machine first?', style: text.headlineSmall),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Swipe the cards. Machine taken? Pick another one.',
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            itemCount: cards.length,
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
              child: FadeSlideIn(
                index: i,
                child: _StartCard(
                  choice: cards[i],
                  catalog: widget.catalog,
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
            for (var i = 0; i < cards.length; i++)
              AnimatedContainer(
                duration: Motion.normal,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _page
                      ? AppColors.primary
                      : AppColors.surfaceMuted,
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
              onPressed: current == null || locked
                  ? null
                  : () => _pick(current),
              icon: const Icon(Icons.play_arrow_rounded, size: 26),
              label: Text(
                locked ? 'Do it later' : 'Start at $currentName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8 + bottom),
          child: Center(
            child: TextButton(
              onPressed: widget.onShowAll,
              child: const Text('See all machines'),
            ),
          ),
        ),
      ],
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({
    required this.choice,
    required this.catalog,
    required this.onTap,
  });

  final core.EquipmentChoice choice;
  final Catalog catalog;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final equipment = catalog.equipmentById(choice.equipmentId)!;
    final recommended = choice.status == core.ChoiceStatus.recommended;
    final locked = choice.status == core.ChoiceStatus.locked;
    final shown = locked
        ? choice.exercises
        : [
            for (final x in choice.exercises)
              if (x.status != core.ChoiceStatus.locked) x,
          ];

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
        child: AnimatedOpacity(
          duration: Motion.normal,
          opacity: locked ? 0.5 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              switch (choice.status) {
                core.ChoiceStatus.recommended => const Tag.primary(
                  'START HERE',
                  icon: Icons.star_rounded,
                ),
                core.ChoiceStatus.locked => const Tag(
                  'LATER',
                  icon: Icons.lock_rounded,
                ),
                _ => const Tag('ALSO OK', icon: Icons.check_rounded),
              },
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: SvgPicture.asset(equipment.artAsset)),
                ),
              ),
              Text(
                equipment.name,
                style: text.headlineSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              for (final x in shown.take(3))
                Text(
                  '${x.exerciseCode} · '
                  '${catalog.exerciseByCode(x.exerciseCode)?.name ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              if (locked)
                Text(
                  'Isolation: after compound exercises',
                  style: text.labelSmall?.copyWith(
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

String _statusLabel(core.ChoiceStatus status) => switch (status) {
  core.ChoiceStatus.recommended => 'recommended',
  core.ChoiceStatus.available => 'available',
  core.ChoiceStatus.locked => 'locked',
  core.ChoiceStatus.done => 'done',
  core.ChoiceStatus.skipped => 'skipped',
};

/// Choose the next equipment. The Rust core decides what is allowed.
class _Picker extends StatelessWidget {
  const _Picker({
    super.key,
    required this.day,
    required this.catalog,
    required this.choices,
    required this.onPick,
    required this.onFinishedTap,
    required this.onClose,
    required this.onFinish,
    required this.onCardio,
    required this.onAdd,
  });

  final ProgramDay day;
  final Catalog catalog;
  final core.SessionChoices choices;
  final ValueChanged<String> onPick;

  /// A done or skipped equipment was tapped.
  final ValueChanged<core.EquipmentChoice> onFinishedTap;
  final VoidCallback onClose;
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
        _SessionHeader(day: day, choices: choices, onClose: onClose),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: _Hint(choices.hint),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Pick a machine', style: text.headlineSmall),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Machine taken? Pick another one.',
                  style: text.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.82,
            ),
            itemCount: choices.equipment.length + 1,
            itemBuilder: (context, i) {
              if (i == choices.equipment.length) {
                return FadeSlideIn(
                  index: i,
                  child: _AddCard(onTap: onAdd),
                );
              }
              final choice = choices.equipment[i];
              return FadeSlideIn(
                index: i,
                child: _EquipmentCard(
                  choice: choice,
                  catalog: catalog,
                  onTap: () => switch (choice.status) {
                    core.ChoiceStatus.locked => _snack(context, choices.hint),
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

  static void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _EquipmentCard extends StatelessWidget {
  const _EquipmentCard({
    required this.choice,
    required this.catalog,
    required this.onTap,
  });

  final core.EquipmentChoice choice;
  final Catalog catalog;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final equipment = catalog.equipmentById(choice.equipmentId)!;
    final status = choice.status;
    final recommended = status == core.ChoiceStatus.recommended;
    final muted = status == core.ChoiceStatus.locked || _finishedStatus(status);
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
                  const SizedBox(height: 26),
                  Expanded(
                    child: Center(child: SvgPicture.asset(equipment.artAsset)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    equipment.name,
                    style: text.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    names.join(' · '),
                    maxLines: 2,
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
                core.ChoiceStatus.recommended => const Tag.primary(
                  'START HERE',
                  icon: Icons.star_rounded,
                ),
                core.ChoiceStatus.locked => const Tag(
                  'LATER',
                  icon: Icons.lock_rounded,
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

/// Treadmill after the weights (spec 3), prefilled from the plan.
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
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 30,
                  color: AppColors.onPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Add exercise',
                textAlign: TextAlign.center,
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Outside your program, just for today',
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(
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
    final start = session?.startedAt;
    final end = session?.finishedAt ?? ref.watch(clockProvider)();
    final minutes = start == null ? null : end.difference(start).inMinutes;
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
