import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/stepper.dart';
import '../../app/widgets/swipe_to_confirm.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/program.dart';
import '../../domain/session.dart';
import '../../src/rust/api/model.dart' as core;
import '../../src/rust/api/progression.dart' as progression;
import 'equipment_intro.dart';
import 'session_logic.dart';

/// An exercise of today's program on the current equipment.
class StageExercise {
  const StageExercise({
    required this.exercise,
    required this.target,
    required this.status,
  });

  final Exercise exercise;
  final ProgramExercise target;
  final core.ChoiceStatus status;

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
    required this.lockedHint,
    required this.onLogged,
    required this.onBack,
  });

  final Equipment equipment;
  final List<StageExercise> exercises;

  /// Shown when a locked option is tapped.
  final String lockedHint;
  final void Function(Exercise exercise, List<SetEntry> sets) onLogged;
  final VoidCallback onBack;

  @override
  ConsumerState<ExerciseStage> createState() => _ExerciseStageState();
}

/// Inputs of one exercise, kept while switching between options.
class _Inputs {
  _Inputs({
    required this.load,
    required this.suggestion,
    required this.last,
    required this.weightKg,
    required this.reps,
  });

  final core.LoadConfig load;
  final core.Suggestion suggestion;
  final List<LoggedSet> last;
  double weightKg;
  List<int> reps;
}

class _ExerciseStageState extends ConsumerState<ExerciseStage> {
  String? _selected;
  final _inputs = <String, _Inputs>{};

  @override
  void initState() {
    super.initState();
    _selectDefault();
  }

  @override
  void didUpdateWidget(ExerciseStage old) {
    super.didUpdateWidget(old);
    final current = _current;
    if (current == null || !current.selectable) _selectDefault();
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
    if (pick != null) _load(pick);
  }

  Future<void> _load(StageExercise item) async {
    final code = item.exercise.code;
    if (_inputs.containsKey(code)) return;
    final uid = ref.read(uidProvider);
    final catalog = ref.read(catalogProvider).requireValue;
    final settings =
        ref.read(userSettingsProvider).value ?? const UserSettings();
    final today = ref.read(clockProvider)();
    final load = loadConfig(item.exercise, widget.equipment, catalog, settings);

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
    if (!item.selectable) {
      final message = item.status == core.ChoiceStatus.done
          ? '${item.exercise.name} sudah selesai.'
          : widget.lockedHint;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    setState(() => _selected = item.exercise.code);
    _load(item);
  }

  void _confirm() {
    final item = _current;
    final inputs = item == null ? null : _inputs[item.exercise.code];
    if (item == null || inputs == null) return;
    widget.onLogged(item.exercise, [
      for (final r in inputs.reps) SetEntry(weightKg: inputs.weightKg, reps: r),
    ]);
  }

  Future<void> _typeWeight(_Inputs inputs) async {
    final controller = TextEditingController(
      text: formatNumber(inputs.weightKg),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        title: const Text('Beban (kg)'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'kg'),
          onSubmitted: (t) => Navigator.pop(context, parseNumber(t)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, parseNumber(controller.text)),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null && value >= 0) setState(() => inputs.weightKg = value);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.exercises.length;
    final remaining = widget.exercises
        .where((e) => e.status != core.ChoiceStatus.done)
        .length;
    return EquipmentIntro(
      equipment: widget.equipment,
      subtitle: count == 1
          ? '1 gerakan hari ini'
          : '$count gerakan hari ini · $remaining tersisa',
      onBack: widget.onBack,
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
              'Pilih gerakan',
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
      core.ChoiceStatus.locked => Icons.lock_rounded,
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
              // On short screens the illustration gives way to the inputs.
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final roomy = constraints.maxHeight >= 200;
                  final info = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Tag.primary(item.exercise.code),
                          const SizedBox(width: 6),
                          Tag(item.exercise.kind.label.toUpperCase()),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.exercise.name,
                        textAlign: TextAlign.center,
                        style: text.headlineSmall,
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
                      const SizedBox(height: 10),
                    ],
                  );
                  if (!roomy) {
                    return Center(
                      child: FittedBox(fit: BoxFit.scaleDown, child: info),
                    );
                  }
                  return Column(
                    children: [
                      const SizedBox(height: 4),
                      Expanded(
                        child: SvgPicture.asset(
                          item.exercise.illustrationAsset,
                          semanticsLabel: item.exercise.name,
                        ),
                      ),
                      const SizedBox(height: 8),
                      info,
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

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, 18, 20, 16 + bottom),
      decoration: const BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 26,
            child: inputs == null
                ? null
                : Align(
                    alignment: Alignment.centerLeft,
                    child: _SuggestionChip(suggestion: inputs.suggestion),
                  ),
          ),
          const SizedBox(height: 6),
          Text(
            inputs == null
                ? 'Memuat catatan terakhir...'
                : _lastText(inputs.last),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          ValueStepper(
            value: inputs == null ? '–' : formatNumber(inputs.weightKg),
            unit: 'kg',
            semanticLabel: 'beban',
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
            onTapValue: inputs == null ? null : () => _typeWeight(inputs),
          ),
          const SizedBox(height: 14),
          if (inputs != null)
            Row(
              children: [
                for (final (i, reps) in inputs.reps.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _RepsTile(
                      setNumber: i + 1,
                      reps: reps,
                      onChanged: (v) => setState(() => inputs.reps[i] = v),
                    ),
                  ),
                ],
              ],
            ),
          const SizedBox(height: 16),
          SwipeToConfirm(
            label: 'Geser untuk simpan',
            enabled: inputs != null,
            onConfirmed: _confirm,
          ),
        ],
      ),
    );
  }

  String _targetText(ProgramExercise target, _Inputs? inputs) {
    final sets = inputs?.reps.length ?? target.sets;
    final reps = target.repsMin == target.repsMax
        ? '${target.repsMin}'
        : '${target.repsMin}–${target.repsMax}';
    return ['$sets set × $reps reps', ?target.note].join(' ');
  }

  String _lastText(List<LoggedSet> last) {
    if (last.isEmpty) return 'Belum ada catatan. Mulai dari beban ringan.';
    final weight = last
        .map((s) => s.weightKg ?? 0)
        .reduce((a, b) => a > b ? a : b);
    final reps = last.map((s) => s.reps?.toString() ?? '–').join(', ');
    final date = parseIsoDate(last.first.date);
    return 'Terakhir ${formatDayMonth(date)}: ${formatKg(weight)} × $reps';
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
    required this.onChanged,
  });

  final int setNumber;
  final int reps;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Text(
            'SET $setNumber',
            style: text.labelSmall?.copyWith(
              color: AppColors.onSurfaceVariant,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 4),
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
                  semanticLabel: 'Kurangi reps set $setNumber',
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
                  semanticLabel: 'Tambah reps set $setNumber',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
