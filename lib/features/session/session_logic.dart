/// Glue between the session screen, the catalog and the Rust core: builds the
/// Rust inputs and turns a progression suggestion into prefilled inputs.
library;

import 'dart:typed_data';

import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/program.dart';
import '../../domain/session.dart';
import '../../src/rust/api/model.dart' as core;
import '../../src/rust/api/progression.dart' as progression;

/// One exercise of the day after "Ganti Variasi": [code] is done instead of
/// the program's [programCode], with the program's target.
class PlanEntry {
  const PlanEntry({required this.programCode, required this.target})
    : code = programCode;

  const PlanEntry.swapped({
    required this.programCode,
    required this.code,
    required this.target,
  });

  final String programCode;
  final String code;
  final ProgramExercise target;

  bool get isSwapped => code != programCode;
}

/// The day's lifting exercises in program order, with this session's swaps.
List<PlanEntry> effectivePlan(ProgramDay day, Map<String, String> swaps) => [
  for (final e in day.exercises)
    if (swaps[e.exerciseCode] case final to? when to != e.exerciseCode)
      PlanEntry.swapped(programCode: e.exerciseCode, code: to, target: e)
    else
      PlanEntry(programCode: e.exerciseCode, target: e),
];

/// Other variations on the same equipment for "Ganti Variasi": the
/// equipment's exercises that are not cardio and not already in the plan.
List<Exercise> swapOptions(
  PlanEntry entry,
  List<PlanEntry> plan,
  Catalog catalog,
) {
  final current = catalog.exerciseByCode(entry.code);
  if (current == null) return const [];
  final taken = {for (final p in plan) p.code};
  return [
    for (final x in catalog.exercisesOf(current.equipmentId))
      if (x.kind != ExerciseKind.cardio &&
          !taken.contains(x.code) &&
          x.code != entry.programCode)
        x,
  ];
}

/// The plan's lifting exercises in order, as the Rust picker wants them.
List<core.PlanItem> planItems(List<PlanEntry> plan, Catalog catalog) => [
  for (final item in plan)
    if (catalog.exerciseByCode(item.code) case final exercise?)
      core.PlanItem(
        exerciseCode: exercise.code,
        equipmentId: exercise.equipmentId,
        kind: switch (exercise.kind) {
          ExerciseKind.compound => core.ExerciseKind.compound,
          ExerciseKind.isolation => core.ExerciseKind.isolation,
          ExerciseKind.core => core.ExerciseKind.core,
          ExerciseKind.cardio => core.ExerciseKind.cardio,
        },
      ),
];

core.LoadConfig loadConfig(
  Exercise exercise,
  Equipment equipment,
  Catalog catalog,
  UserSettings settings,
) => core.LoadConfig(
  loadType: switch (catalog.loadTypeOf(exercise)) {
    LoadType.selectorized => core.LoadType.selectorized,
    LoadType.plateLoaded => core.LoadType.plateLoaded,
    LoadType.dumbbell => core.LoadType.dumbbell,
    LoadType.cardio => core.LoadType.cardio,
  },
  incrementKg:
      settings.incrementOverrides[equipment.id] ??
      equipment.defaultIncrementKg ??
      2.5,
  dumbbellWeightsKg: Float64List.fromList(settings.dumbbellWeightsKg),
);

/// Week 1..6 of the deload cycle; week 1 when the start date is unknown.
int weekInCycle(UserSettings settings, DateTime today) {
  final start = settings.cycleStartDate;
  if (start == null) return 1;
  try {
    return progression.weekInCycle(
      cycleStart: start,
      today: formatIsoDate(today),
    );
  } on Object {
    return 1;
  }
}

/// What the inputs start with for one exercise.
class Prefill {
  const Prefill({required this.weightKg, required this.reps});

  /// `null` when the exercise was never logged.
  final double? weightKg;

  /// One entry per set.
  final List<int> reps;
}

/// Weight from the suggestion; reps from the previous session when the
/// weight stays, otherwise the bottom of the rep range (a new weight starts
/// low and climbs, spec 3 "double progression").
Prefill prefill({
  required ProgramExercise target,
  required List<LoggedSet> last,
  required core.Suggestion suggestion,
}) {
  int lastReps(int i) =>
      (i < last.length ? last[i].reps : null) ?? target.repsMin;
  return switch (suggestion) {
    core.Suggestion_NoData() => Prefill(
      weightKg: null,
      reps: List.filled(target.sets, target.repsMin),
    ),
    core.Suggestion_Hold(:final weightKg) => Prefill(
      weightKg: weightKg,
      reps: [for (var i = 0; i < target.sets; i++) lastReps(i)],
    ),
    core.Suggestion_Increase(:final toKg) => Prefill(
      weightKg: toKg,
      reps: List.filled(target.sets, target.repsMin),
    ),
    core.Suggestion_Deload(:final toKg, :final sets) => Prefill(
      weightKg: toKg,
      reps: List.filled(sets, target.repsMax),
    ),
  };
}

/// Short text for the suggestion chip.
String suggestionTitle(core.Suggestion suggestion) => switch (suggestion) {
  core.Suggestion_NoData() => 'Gerakan baru: mulai ringan',
  core.Suggestion_Hold(:final weightKg) => 'Tahan di ${formatKg(weightKg)}',
  core.Suggestion_Increase(:final toKg) => 'Naik ke ${formatKg(toKg)}',
  core.Suggestion_Deload(:final toKg) => 'Deload: ${formatKg(toKg)}',
};

String? suggestionReason(core.Suggestion suggestion) => switch (suggestion) {
  core.Suggestion_NoData() => null,
  core.Suggestion_Hold(:final reason) => reason,
  core.Suggestion_Increase(:final reason) => reason,
  core.Suggestion_Deload(:final reason) => reason,
};

/// The next lighter weight step, never below 0.
double previousWeight(double current, core.LoadConfig load) {
  if (load.loadType == core.LoadType.dumbbell &&
      load.dumbbellWeightsKg.isNotEmpty) {
    final lighter = load.dumbbellWeightsKg.where((w) => w < current - 1e-6);
    return lighter.isEmpty ? current : lighter.reduce((a, b) => a > b ? a : b);
  }
  final next = current - load.incrementKg;
  return next < 0 ? 0 : next;
}

/// First weight to show when there is no history: the lightest step.
double startWeight(core.LoadConfig load) {
  if (load.loadType == core.LoadType.dumbbell &&
      load.dumbbellWeightsKg.isNotEmpty) {
    return load.dumbbellWeightsKg.reduce((a, b) => a < b ? a : b);
  }
  return load.incrementKg;
}
