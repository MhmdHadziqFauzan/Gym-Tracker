import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/exercise_motion.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/number_dialog.dart';
import '../../app/widgets/stepper.dart';
import '../../app/widgets/swipe_to_confirm.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/program.dart';
import '../../domain/session.dart';
import '../../src/rust/api/insights.dart' as insights;
import '../../src/rust/api/model.dart' as core;
import '../../src/rust/api/progression.dart' as progression;
import 'equipment_intro.dart';
import 'load_helper.dart';
import 'record_burst.dart';
import 'session_logic.dart';
import 'workout_clock.dart';

/// An exercise of today's plan on the current equipment.
class StageExercise {
  const StageExercise({
    required this.exercise,
    required this.entry,
    required this.status,
    this.swapOptions = const [],
  });

  /// What is done today (the swapped variation, if any).
  final Exercise exercise;
  final PlanEntry entry;
  final core.ChoiceStatus status;

  /// Other variations on this equipment ("Ganti Variasi").
  final List<Exercise> swapOptions;

  ProgramExercise get target => entry.target;

  bool get selectable =>
      status == core.ChoiceStatus.recommended ||
      status == core.ChoiceStatus.available;
}

/// One equipment: intro animation, today's exercise options on it, and the
/// inputs for the chosen exercise with swipe-to-confirm.
class ExerciseStage extends ConsumerStatefulWidget {
  const ExerciseStage({
    super.key,
    required this.equipment,
    required this.exercises,
    required this.onLogged,
    required this.onSetDone,
    required this.onReopen,
    required this.onSkip,
    required this.onUnskip,
    required this.onSwap,
    required this.onBack,
    required this.onChangeMachine,
    this.resumed = false,
  });

  final Equipment equipment;
  final List<StageExercise> exercises;
  final void Function(StageExercise item, List<SetEntry> sets) onLogged;

  /// A set was ticked off (starts the rest timer). [setNumber] is 1-based.
  final void Function(StageExercise item, int setNumber, int totalSets)
  onSetDone;

  /// A done option was tapped: offer to undo its sets.
  final ValueChanged<StageExercise> onReopen;
  final ValueChanged<StageExercise> onSkip;
  final ValueChanged<StageExercise> onUnskip;

  /// Swap to [code], or back to the program exercise with `null`.
  final void Function(StageExercise item, String? code) onSwap;
  final VoidCallback onBack;
  final VoidCallback onChangeMachine;

  /// Opened again after leaving the session: no intro animation.
  final bool resumed;

  @override
  ConsumerState<ExerciseStage> createState() => _ExerciseStageState();
}

/// What was typed and ticked off but not saved yet, for the running session.
/// Outlives the page, so leaving for another menu during a rest loses
/// nothing. Gone after a reset (new [SessionInfo.startedAt]).
class StageDrafts {
  final _inputs = <String, _Inputs>{};

  /// Equipment ID → chosen exercise code.
  final _selected = <String, String>{};
}

final stageDraftsProvider = Provider<StageDrafts>((ref) {
  ref
    ..watch(uidProvider)
    ..watch(todaySessionIdProvider)
    ..watch(todaySessionProvider.select((s) => (s?.startedAt, s?.dayId)));
  return StageDrafts();
});

/// Inputs of one exercise, kept while switching between options.
class _Inputs {
  _Inputs({
    required this.load,
    required this.suggestion,
    required this.last,
    required this.weightKg,
    required this.reps,
  });

  core.LoadConfig load;
  final core.Suggestion suggestion;
  final List<LoggedSet> last;

  /// Working weight (every set but the last).
  double weightKg;

  /// Weight of the last set when it differs (top set, owner 2026-12-23);
  /// `null` = same as [weightKg].
  double? lastWeightKg;
  List<int> reps;

  /// Reps in reserve of the last set, optional.
  int? rir;

  /// Set numbers ticked off (1-based).
  final done = <int>{};

  /// The record animation was shown.
  bool celebrated = false;

  double get lastSetKg => lastWeightKg ?? weightKg;

  List<SetEntry> entries() => [
    for (final (i, r) in reps.indexed)
      i == reps.length - 1
          ? SetEntry(weightKg: lastSetKg, reps: r, rir: rir)
          : SetEntry(weightKg: weightKg, reps: r),
  ];
}

class _ExerciseStageState extends ConsumerState<ExerciseStage> {
  String? _selected;

  /// Program code of the selected slot, kept across a swap.
  String? _selectedProgram;
  late final _drafts = ref.read(stageDraftsProvider);
  Map<String, _Inputs> get _inputs => _drafts._inputs;

  @override
  void initState() {
    super.initState();
    final before = _drafts._selected[widget.equipment.id];
    final item = widget.exercises
        .where((e) => e.selectable && e.exercise.code == before)
        .firstOrNull;
    if (item == null) return _selectDefault();
    _selected = before;
    _selectedProgram = item.entry.programCode;
    _load(item);
  }

  @override
  void didUpdateWidget(ExerciseStage old) {
    super.didUpdateWidget(old);
    final current = _current;
    if (current != null && current.selectable) return;
    // After "Ganti Variasi" the code changes but the program slot stays.
    final swapped = widget.exercises
        .where((e) => e.selectable && e.entry.programCode == _selectedProgram)
        .firstOrNull;
    if (swapped != null) {
      _selected = swapped.exercise.code;
      _load(swapped);
    } else {
      _selectDefault();
    }
  }

  StageExercise? get _current {
    for (final e in widget.exercises) {
      if (e.exercise.code == _selected) return e;
    }
    return null;
  }

  void _selectDefault() {
    final options = widget.exercises;
    final pick =
        options
            .where((e) => e.status == core.ChoiceStatus.recommended)
            .firstOrNull ??
        options.where((e) => e.selectable).firstOrNull ??
        options.firstOrNull;
    _selected = pick?.exercise.code;
    _selectedProgram = pick?.entry.programCode;
    if (pick != null) _load(pick);
  }

  Future<void> _load(StageExercise item) async {
    final code = item.exercise.code;
    _drafts._selected[widget.equipment.id] = code;
    final uid = ref.read(uidProvider);
    final catalog = ref.read(catalogProvider).requireValue;
    final settings =
        ref.read(userSettingsProvider).value ?? const UserSettings();
    final today = ref.read(clockProvider)();
    final load = loadConfig(item.exercise, widget.equipment, catalog, settings);
    if (_inputs[code] case final kept?) {
      // The plates may have changed in Settings meanwhile.
      kept.load = load;
      return;
    }

    final last = uid == null
        ? const <LoggedSet>[]
        : await ref
              .read(sessionRepositoryProvider)
              .lastSessionSets(
                uid,
                code,
                excludeSessionId: ref.read(todaySessionIdProvider),
              );
    if (!mounted) return;

    final target = item.target;
    final suggestion = progression.suggestNext(
      target: core.Target(
        sets: target.sets,
        repsMin: target.repsMin,
        repsMax: target.repsMax,
      ),
      lastSession: [
        for (final s in last)
          core.SetResult(weightKg: s.weightKg, reps: s.reps, rir: s.rir),
      ],
      load: load,
      weekInCycle: weekInCycle(settings, today),
    );
    final start = prefill(target: target, last: last, suggestion: suggestion);
    setState(() {
      _inputs[code] = _Inputs(
        load: load,
        suggestion: suggestion,
        last: last,
        weightKg: start.weightKg ?? startWeight(load),
        reps: start.reps,
      );
    });
  }

  void _select(StageExercise item) {
    switch (item.status) {
      case core.ChoiceStatus.done:
        widget.onReopen(item);
      case core.ChoiceStatus.skipped:
        widget.onUnskip(item);
      case core.ChoiceStatus.recommended || core.ChoiceStatus.available:
        setState(() {
          _selected = item.exercise.code;
          _selectedProgram = item.entry.programCode;
        });
        _load(item);
    }
  }

  /// Celebrates once per exercise when a set beats everything before today.
  void _checkRecord(
    StageExercise item,
    _Inputs inputs,
    Iterable<SetEntry> sets,
  ) {
    if (inputs.celebrated) return;
    final best = ref.read(previousBestProvider(item.exercise.code)).value;
    if (best == null) return;
    for (final s in sets) {
      final kind = insights.checkRecord(
        bestWeightKg: best.bestWeightKg,
        bestE1RmKg: best.bestE1RmKg,
        weightKg: s.weightKg ?? 0,
        reps: s.reps ?? 0,
      );
      if (kind == null) continue;
      inputs.celebrated = true;
      showRecordBurst(
        context,
        title: 'New record!',
        subtitle:
            '${item.exercise.name}: '
            '${formatKg(s.weightKg!)} × ${s.reps}',
      );
      return;
    }
  }

  void _confirm() {
    final item = _current;
    final inputs = item == null ? null : _inputs[item.exercise.code];
    if (item == null || inputs == null) return;
    _checkRecord(item, inputs, inputs.entries().reversed);
    widget.onLogged(item, inputs.entries());
  }

  void _toggleSet(StageExercise item, _Inputs inputs, int number) {
    final wasDone = inputs.done.contains(number);
    setState(() {
      wasDone ? inputs.done.remove(number) : inputs.done.add(number);
    });
    if (!wasDone) {
      HapticFeedback.mediumImpact();
      _checkRecord(item, inputs, [inputs.entries()[number - 1]]);
      widget.onSetDone(item, number, inputs.reps.length);
    }
  }

  Future<double?> _typeWeight(double current) => showNumberDialog(
    context,
    title: 'Weight (kg)',
    initial: current,
    suffix: 'kg',
    helper: 'Plates can be combined, e.g. 5 + 2.5 = 7.5',
  );

  Future<void> _chooseSwap(StageExercise item) async {
    final catalog = ref.read(catalogProvider).requireValue;
    final program = catalog.exerciseByCode(item.entry.programCode);
    final picked = await showModalBottomSheet<String>(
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
              Text('Switch variation', style: text.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Only for this session. Target sets and reps stay the same.',
                style: text.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              if (item.entry.isSwapped && program != null)
                _SwapTile(
                  exercise: program,
                  label: 'Back to program',
                  onTap: () => Navigator.pop(context, ''),
                ),
              for (final x in item.swapOptions)
                _SwapTile(
                  exercise: x,
                  onTap: () => Navigator.pop(context, x.code),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null) return;
    widget.onSwap(item, picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the best values ready for the record check.
    if (_selected case final code?) ref.watch(previousBestProvider(code));
    final count = widget.exercises.length;
    final remaining = widget.exercises.where((e) => e.selectable).length;
    return EquipmentIntro(
      equipment: widget.equipment,
      subtitle: count == 1
          ? '1 exercise today'
          : '$count exercises today · $remaining left',
      onBack: widget.onBack,
      animate: !widget.resumed,
      trailing: const WorkoutClock(),
      body: Column(
        children: [
          if (count > 1) _options(),
          Expanded(child: _exerciseView()),
          _panel(),
        ],
      ),
    );
  }

  Widget _options() {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Pick an exercise',
              style: text.labelLarge?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
          Row(
            children: [
              for (final (i, item) in widget.exercises.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _option(item)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _option(StageExercise item) {
    final text = Theme.of(context).textTheme;
    final selected = item.exercise.code == _selected;
    final status = item.status;
    final icon = switch (status) {
      core.ChoiceStatus.done => Icons.check_circle_rounded,
      core.ChoiceStatus.skipped => Icons.redo_rounded,
      _ => null,
    };
    return Pressable(
      onTap: () => _select(item),
      semanticLabel: '${item.exercise.code} ${item.exercise.name}',
      child: AnimatedContainer(
        duration: Motion.normal,
        curve: Motion.curve,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.12)
              : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: AnimatedOpacity(
          duration: Motion.normal,
          opacity: item.selectable ? 1 : 0.45,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    item.exercise.code,
                    style: text.labelMedium?.copyWith(
                      color: selected
                          ? AppColors.primary
                          : AppColors.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  if (icon != null)
                    Icon(icon, size: 16, color: AppColors.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                item.exercise.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.labelLarge?.copyWith(height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _exerciseView() {
    final text = Theme.of(context).textTheme;
    final item = _current;
    final canSwap =
        item != null &&
        item.selectable &&
        (item.swapOptions.isNotEmpty || item.entry.isSwapped);
    return AnimatedSwitcher(
      duration: Motion.slow,
      switchInCurve: Motion.curve,
      switchOutCurve: Motion.curve,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween(begin: 0.94, end: 1.0).animate(a),
          child: child,
        ),
      ),
      child: item == null
          ? const SizedBox.shrink()
          : Padding(
              key: ValueKey(item.exercise.code),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              // The moving illustration always stays (owner, 2026-12-29): with
              // little height it stands beside the name instead of above it.
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final roomy = constraints.maxHeight >= 250;
                  final info = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Shrinks beside the change button with three labels.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Tag.primary(item.exercise.code),
                            const SizedBox(width: 6),
                            Tag(item.exercise.kind.label.toUpperCase()),
                            if (item.entry.isSwapped) ...[
                              const SizedBox(width: 6),
                              const Tag('VARIATION', icon: Icons.swap_horiz),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.exercise.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleLarge,
                      ),
                      Text(
                        item.exercise.note,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                      if (canSwap)
                        TextButton.icon(
                          onPressed: () => _chooseSwap(item),
                          icon: const Icon(Icons.swap_horiz, size: 18),
                          label: const Text('Switch variation'),
                          style: TextButton.styleFrom(
                            textStyle: text.labelLarge,
                            visualDensity: VisualDensity.compact,
                          ),
                        )
                      else
                        const SizedBox(height: 10),
                    ],
                  );
                  final change = _ChangeMachineButton(
                    onTap: widget.onChangeMachine,
                  );
                  if (!roomy) {
                    return Row(
                      children: [
                        Expanded(child: ExerciseMotion(item.exercise)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: info,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        change,
                      ],
                    );
                  }
                  return Column(
                    children: [
                      const SizedBox(height: 4),
                      Expanded(child: ExerciseMotion(item.exercise)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          // Keeps the name in the middle.
                          const SizedBox(width: _ChangeMachineButton.size),
                          Expanded(child: info),
                          change,
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
    );
  }

  Widget _panel() {
    final text = Theme.of(context).textTheme;
    final item = _current;
    final inputs = item == null ? null : _inputs[item.exercise.code];
    final target = item?.target;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final sets = inputs?.reps.length ?? target?.sets ?? 0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, 14, 20, 14 + bottom),
      decoration: const BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TARGET',
                      style: text.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      target == null ? '' : _targetText(target, inputs),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (item != null && item.selectable)
                TextButton.icon(
                  onPressed: () => widget.onSkip(item),
                  icon: const Icon(Icons.redo_rounded, size: 18),
                  label: const Text('Skip'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.onSurfaceVariant,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 26,
            child: inputs == null
                ? null
                : Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _SuggestionChip(suggestion: inputs.suggestion),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Pressable(
                        semanticLabel: 'Warm-up and plates',
                        onTap: () => showLoadHelper(
                          context,
                          workingKg: inputs.weightKg,
                          load: inputs.load,
                          plates:
                              (ref.read(userSettingsProvider).value ??
                                      const UserSettings())
                                  .plateSizesKg,
                        ),
                        child: Tag(
                          inputs.load.loadType == core.LoadType.plateLoaded
                              ? 'Plates & warm-up'
                              : 'Warm-up',
                          icon: Icons.local_fire_department_rounded,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            inputs == null ? 'Loading last session...' : _lastText(inputs.last),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          if (inputs == null || sets < 2)
            ValueStepper(
              value: inputs == null ? '–' : formatNumber(inputs.weightKg),
              unit: 'kg',
              semanticLabel: 'weight',
              onMinus: inputs == null || inputs.weightKg <= 0
                  ? null
                  : () => setState(
                      () => inputs.weightKg = previousWeight(
                        inputs.weightKg,
                        inputs.load,
                      ),
                    ),
              onPlus: inputs == null
                  ? null
                  : () => setState(
                      () => inputs.weightKg = progression.nextWeight(
                        currentKg: inputs.weightKg,
                        load: inputs.load,
                      ),
                    ),
              onTapValue: inputs == null
                  ? null
                  : () async {
                      final v = await _typeWeight(inputs.weightKg);
                      if (v != null) setState(() => inputs.weightKg = v);
                    },
            )
          else
            _weights(inputs, sets),
          const SizedBox(height: 12),
          if (inputs != null && item != null)
            Row(
              children: [
                for (final (i, reps) in inputs.reps.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _RepsTile(
                      setNumber: i + 1,
                      reps: reps,
                      done: inputs.done.contains(i + 1),
                      onChanged: (v) => setState(() => inputs.reps[i] = v),
                      onToggleDone: () => _toggleSet(item, inputs, i + 1),
                    ),
                  ),
                ],
              ],
            ),
          if (inputs != null) ...[
            const SizedBox(height: 10),
            _RirPicker(
              value: inputs.rir,
              onChanged: (v) => setState(() => inputs.rir = v),
            ),
          ],
          const SizedBox(height: 12),
          SwipeToConfirm(
            label: 'Slide to save',
            enabled: inputs != null && (item?.selectable ?? false),
            onConfirmed: _confirm,
          ),
        ],
      ),
    );
  }

  /// Working weight and last-set weight side by side (owner, 2026-12-23:
  /// the last set is often heavier, to failure).
  Widget _weights(_Inputs inputs, int sets) {
    final heavier = inputs.lastSetKg > inputs.weightKg + 1e-6;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _WeightBox(
            label: sets == 2 ? 'SET 1' : 'SET 1–${sets - 1}',
            value: inputs.weightKg,
            semanticLabel: 'working set weight',
            onMinus: inputs.weightKg <= 0
                ? null
                : () => setState(
                    () => inputs.weightKg = previousWeight(
                      inputs.weightKg,
                      inputs.load,
                    ),
                  ),
            onPlus: () => setState(
              () => inputs.weightKg = progression.nextWeight(
                currentKg: inputs.weightKg,
                load: inputs.load,
              ),
            ),
            onType: () async {
              final v = await _typeWeight(inputs.weightKg);
              if (v != null) setState(() => inputs.weightKg = v);
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _WeightBox(
            label: 'LAST SET',
            value: inputs.lastSetKg,
            highlight: heavier,
            semanticLabel: 'last set weight',
            onMinus: inputs.lastSetKg <= 0
                ? null
                : () => setState(
                    () => _setLast(
                      inputs,
                      previousWeight(inputs.lastSetKg, inputs.load),
                    ),
                  ),
            onPlus: () => setState(
              () => _setLast(
                inputs,
                progression.nextWeight(
                  currentKg: inputs.lastSetKg,
                  load: inputs.load,
                ),
              ),
            ),
            onType: () async {
              final v = await _typeWeight(inputs.lastSetKg);
              if (v != null) setState(() => _setLast(inputs, v));
            },
          ),
        ),
      ],
    );
  }

  /// Back to "same as the working weight" when it matches again, so the
  /// last set follows later changes of the working weight.
  void _setLast(_Inputs inputs, double kg) {
    inputs.lastWeightKg = (kg - inputs.weightKg).abs() < 1e-6 ? null : kg;
  }

  String _targetText(ProgramExercise target, _Inputs? inputs) {
    final sets = inputs?.reps.length ?? target.sets;
    final reps = target.repsMin == target.repsMax
        ? '${target.repsMin}'
        : '${target.repsMin}–${target.repsMax}';
    return ['${plural(sets, 'set')} × $reps reps', ?target.note].join(' ');
  }

  String _lastText(List<LoggedSet> last) {
    if (last.isEmpty) return 'No history yet. Start light.';
    final weights = {for (final s in last) s.weightKg ?? 0};
    final weight = weights.length == 1
        ? formatKg(weights.first)
        : '${weights.map(formatNumber).join('/')} kg';
    final reps = last.map((s) => s.reps?.toString() ?? '–').join(', ');
    final date = parseIsoDate(last.first.date);
    return 'Last time ${formatDayMonth(date)}: $weight × $reps';
  }
}

/// Machine taken? Opens the machine list without losing this one.
class _ChangeMachineButton extends StatelessWidget {
  const _ChangeMachineButton({required this.onTap});

  static const size = 48.0;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Change machine',
    child: Pressable(
      onTap: onTap,
      semanticLabel: 'Change machine',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.surfaceAlt,
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.45)),
        ),
        child: const Icon(
          Icons.sync_rounded,
          size: 24,
          color: AppColors.primary,
        ),
      ),
    ),
  );
}

class _WeightBox extends StatelessWidget {
  const _WeightBox({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
    required this.onType,
    required this.semanticLabel,
    this.highlight = false,
  });

  final String label;
  final double value;
  final VoidCallback? onMinus;
  final VoidCallback onPlus;
  final VoidCallback onType;
  final String semanticLabel;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: Motion.normal,
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.primary.withValues(alpha: 0.1)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlight ? AppColors.primary : AppColors.border,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: text.labelSmall?.copyWith(
              color: highlight ? AppColors.primary : AppColors.onSurfaceVariant,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 2),
          ValueStepper(
            large: false,
            value: formatNumber(value),
            unit: 'kg',
            semanticLabel: semanticLabel,
            onMinus: onMinus,
            onPlus: onPlus,
            onTapValue: onType,
          ),
        ],
      ),
    );
  }
}

/// Optional reps in reserve of the last set (spec 5.2, 0-4).
class _RirPicker extends StatelessWidget {
  const _RirPicker({required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message:
                'Reps in reserve: how many more reps you could still have done '
                'on the last set. 0 = to failure. Optional.',
            triggerMode: TooltipTriggerMode.tap,
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    'Reps in reserve (RIR)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: AppColors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        for (final v in const [0, 1, 2, 3, 4]) ...[
          const SizedBox(width: 6),
          Pressable(
            onTap: () => onChanged(value == v ? null : v),
            semanticLabel: 'RIR $v',
            child: AnimatedContainer(
              duration: Motion.fast,
              width: 34,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: value == v ? AppColors.primary : AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                v == 4 ? '4+' : '$v',
                style: text.labelLarge?.copyWith(
                  color: value == v ? AppColors.onPrimary : null,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SwapTile extends StatelessWidget {
  const _SwapTile({required this.exercise, required this.onTap, this.label});

  final Exercise exercise;
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: SizedBox(
        width: 52,
        child: SvgPicture.asset(exercise.illustrationAsset),
      ),
      title: Text('${exercise.code} · ${exercise.name}'),
      subtitle: Text(label ?? exercise.note),
      trailing: Icon(
        label == null ? Icons.swap_horiz : Icons.undo_rounded,
        color: AppColors.primary,
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.suggestion});

  final core.Suggestion suggestion;

  @override
  Widget build(BuildContext context) {
    final icon = switch (suggestion) {
      core.Suggestion_Increase() => Icons.trending_up_rounded,
      core.Suggestion_Deload() => Icons.trending_down_rounded,
      core.Suggestion_Hold() => Icons.trending_flat_rounded,
      core.Suggestion_NoData() => Icons.auto_awesome_rounded,
    };
    final increase = suggestion is core.Suggestion_Increase;
    final reason = suggestionReason(suggestion);
    return Pressable(
      onTap: reason == null
          ? null
          : () => ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(reason))),
      child: FadeSlideIn(
        offset: const Offset(12, 0),
        child: increase
            ? Tag.primary(suggestionTitle(suggestion), icon: icon)
            : Tag(suggestionTitle(suggestion), icon: icon),
      ),
    );
  }
}

class _RepsTile extends StatelessWidget {
  const _RepsTile({
    required this.setNumber,
    required this.reps,
    required this.done,
    required this.onChanged,
    required this.onToggleDone,
  });

  final int setNumber;
  final int reps;
  final bool done;
  final ValueChanged<int> onChanged;

  /// Tick the set off: starts the rest timer.
  final VoidCallback onToggleDone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: Motion.normal,
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      decoration: BoxDecoration(
        color: done
            ? AppColors.primary.withValues(alpha: 0.1)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: done ? AppColors.primary : AppColors.border),
      ),
      child: Column(
        children: [
          Pressable(
            onTap: onToggleDone,
            semanticLabel: done
                ? 'Set $setNumber done'
                : 'Mark set $setNumber done',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: Motion.fast,
                      child: Icon(
                        done
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        key: ValueKey(done),
                        size: 16,
                        color: done
                            ? AppColors.primary
                            : AppColors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'SET $setNumber',
                      style: text.labelSmall?.copyWith(
                        color: done
                            ? AppColors.primary
                            : AppColors.onSurfaceVariant,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                StepButton(
                  icon: Icons.remove_rounded,
                  size: 30,
                  onTap: reps > 0 ? () => onChanged(reps - 1) : null,
                  semanticLabel: 'Decrease reps for set $setNumber',
                ),
                AnimatedSwitcher(
                  duration: Motion.fast,
                  child: Text(
                    '$reps',
                    key: ValueKey(reps),
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                StepButton(
                  icon: Icons.add_rounded,
                  size: 30,
                  onTap: () => onChanged(reps + 1),
                  semanticLabel: 'Increase reps for set $setNumber',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
