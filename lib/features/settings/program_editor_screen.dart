import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/stepper.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/program.dart';
import '../session/add_exercise_sheet.dart';
import '../session/session_logic.dart';

/// Edits one program day (spec 7.7): drag to reorder, swipe to remove, tap
/// for sets, reps and rest. Every change is saved at once.
class ProgramEditorScreen extends ConsumerStatefulWidget {
  const ProgramEditorScreen({super.key, required this.dayId});

  final String dayId;

  @override
  ConsumerState<ProgramEditorScreen> createState() =>
      _ProgramEditorScreenState();
}

class _ProgramEditorScreenState extends ConsumerState<ProgramEditorScreen> {
  /// The edited day; shown at once, before the stream answers.
  ProgramDay? _draft;

  void _save(ProgramDay day) {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    ref.read(userRepositoryProvider).saveDay(uid, day);
    setState(() => _draft = day);
  }

  void _setExercise(ProgramDay day, int i, ProgramExercise e) => _save(
    day.copyWith(
      exercises: [for (final (n, x) in day.exercises.indexed) n == i ? e : x],
    ),
  );

  void _remove(ProgramDay day, int i, String name) {
    _save(day.copyWith(exercises: [...day.exercises]..removeAt(i)));
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$name removed'),
          persist: false,
          action: SnackBarAction(label: 'UNDO', onPressed: () => _save(day)),
        ),
      );
  }

  Future<void> _add(Catalog catalog, ProgramDay day) async {
    final x = await showAddExerciseSheet(
      context,
      groups: addableExercises(catalog, effectivePlan(day, const {})),
      note: 'Adds to ${day.title} in your program.',
    );
    if (x == null || !mounted) return;
    final target = extraTarget(
      x,
      ref.read(programProvider).value?.days ?? const [],
    );
    _save(day.copyWith(exercises: [...day.exercises, target]));
  }

  Future<void> _reset(ProgramDay day) async {
    final seed = await ref.read(programSeedProvider.future);
    final original = seed.days.where((d) => d.dayId == day.dayId).firstOrNull;
    if (original == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        title: Text('Reset ${day.title}?'),
        content: const Text(
          'Back to the original exercises and targets. Logged workouts stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    final uid = ref.read(uidProvider);
    if (ok != true || uid == null || !mounted) return;
    ref.read(userRepositoryProvider).saveDay(uid, original, edited: false);
    setState(() => _draft = original);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final catalog = ref.watch(catalogProvider).value;
    final day = _draft ?? ref.watch(programProvider).value?.byId(widget.dayId);
    if (catalog == null || day == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final treadmill = day.treadmill;
    return Scaffold(
      appBar: AppBar(
        title: Text(day.title),
        actions: [
          IconButton(
            tooltip: 'Reset to the original',
            onPressed: () => _reset(day),
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(catalog, day),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add exercise'),
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        header: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            'Drag to reorder, swipe to remove, tap to change the target.',
            style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        footer: treadmill == null
            ? null
            : Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Text('Treadmill', style: text.titleMedium),
                      const SizedBox(height: 8),
                      ValueStepper(
                        large: false,
                        value: '${treadmill.minutes}',
                        unit: 'min',
                        semanticLabel: 'treadmill minutes',
                        onMinus: treadmill.minutes <= 5
                            ? null
                            : () => _minutes(day, treadmill, -5),
                        onPlus: () => _minutes(day, treadmill, 5),
                      ),
                    ],
                  ),
                ),
              ),
        proxyDecorator: (child, _, animation) => ScaleTransition(
          scale: Tween(begin: 1.0, end: 1.03).animate(animation),
          child: Material(color: Colors.transparent, child: child),
        ),
        itemCount: day.exercises.length,
        onReorderItem: (from, to) {
          HapticFeedback.selectionClick();
          final list = [...day.exercises];
          list.insert(to, list.removeAt(from));
          _save(day.copyWith(exercises: list));
        },
        itemBuilder: (context, i) {
          final e = day.exercises[i];
          final x = catalog.exerciseByCode(e.exerciseCode);
          final name = x?.name ?? e.exerciseCode;
          return Dismissible(
            key: ValueKey(e.exerciseCode),
            // A training day keeps at least one exercise.
            direction: day.exercises.length == 1
                ? DismissDirection.none
                : DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              child: const Icon(Icons.delete_rounded, color: AppColors.error),
            ),
            onDismissed: (_) => _remove(day, i, name),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                  leading: x == null
                      ? null
                      : SizedBox(
                          width: 54,
                          child: SvgPicture.asset(x.illustrationAsset),
                        ),
                  title: Text(name),
                  subtitle: Text('${e.targetLabel} · rest ${e.restSeconds} s'),
                  trailing: const Icon(Icons.drag_handle_rounded),
                  onTap: () => _editTarget(day, i, name),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _minutes(ProgramDay day, TreadmillPlan t, int by) => _save(
    day.copyWith(
      treadmill: () => TreadmillPlan(
        exerciseCode: t.exerciseCode,
        minutes: t.minutes + by,
        incline: t.incline,
        speedKmh: t.speedKmh,
      ),
    ),
  );

  Future<void> _editTarget(
    ProgramDay day,
    int i,
    String name,
  ) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surfaceAlt,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        final now = _draft ?? day;
        final e = now.exercises[i];
        void set(ProgramExercise next) {
          _setExercise(now, i, next);
          refresh(() {});
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 14),
                ValueStepper(
                  large: false,
                  value: '${e.sets}',
                  unit: e.sets == 1 ? 'set' : 'sets',
                  semanticLabel: 'sets',
                  onMinus: e.sets <= 1
                      ? null
                      : () => set(e.copyWith(sets: e.sets - 1)),
                  onPlus: e.sets >= 8
                      ? null
                      : () => set(e.copyWith(sets: e.sets + 1)),
                ),
                const SizedBox(height: 14),
                ValueStepper(
                  large: false,
                  value: '${e.repsMin}',
                  unit: 'reps, lower end',
                  semanticLabel: 'lowest reps',
                  onMinus: e.repsMin <= 1
                      ? null
                      : () => set(e.copyWith(repsMin: e.repsMin - 1)),
                  onPlus: e.repsMin >= e.repsMax
                      ? null
                      : () => set(e.copyWith(repsMin: e.repsMin + 1)),
                ),
                const SizedBox(height: 14),
                ValueStepper(
                  large: false,
                  value: '${e.repsMax}',
                  unit: 'reps, upper end',
                  semanticLabel: 'highest reps',
                  onMinus: e.repsMax <= e.repsMin
                      ? null
                      : () => set(e.copyWith(repsMax: e.repsMax - 1)),
                  onPlus: e.repsMax >= 50
                      ? null
                      : () => set(e.copyWith(repsMax: e.repsMax + 1)),
                ),
                const SizedBox(height: 14),
                ValueStepper(
                  large: false,
                  value: '${e.restSeconds}',
                  unit: 'seconds of rest',
                  semanticLabel: 'rest',
                  onMinus: e.restSeconds <= 15
                      ? null
                      : () => set(e.copyWith(restSeconds: e.restSeconds - 15)),
                  onPlus: e.restSeconds >= 600
                      ? null
                      : () => set(e.copyWith(restSeconds: e.restSeconds + 15)),
                ),
                const SizedBox(height: 8),
                Text(
                  '${plural(e.sets, 'set')} × ${e.repsMin}–${e.repsMax} reps',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
