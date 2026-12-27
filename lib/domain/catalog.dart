/// Equipment and exercise catalog (spec section 4). Read-only data bundled as
/// assets in `assets/seed/`.
library;

import '../src/rust/api/model.dart' as core;

enum LoadType {
  selectorized,
  plateLoaded,
  dumbbell,
  cardio;

  static LoadType parse(String value) => switch (value) {
    'selectorized' => selectorized,
    'plate_loaded' => plateLoaded,
    'dumbbell' => dumbbell,
    'cardio' => cardio,
    _ => throw FormatException('Unknown load type: $value'),
  };

  String get label => switch (this) {
    selectorized => 'Selectorized',
    plateLoaded => 'Plate-loaded',
    dumbbell => 'Dumbbell',
    cardio => 'Cardio',
  };
}

enum ExerciseKind {
  compound,
  isolation,
  core,
  cardio;

  static ExerciseKind parse(String value) => ExerciseKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => throw FormatException('Unknown exercise kind: $value'),
  );

  String get label => switch (this) {
    compound => 'Compound',
    isolation => 'Isolation',
    core => 'Core',
    cardio => 'Cardio',
  };
}

class Equipment {
  const Equipment({
    required this.id,
    required this.name,
    required this.exerciseCodes,
    required this.loadType,
    required this.defaultIncrementKg,
    required this.photos,
  });

  factory Equipment.fromJson(Map<String, dynamic> json) => Equipment(
    id: json['id'] as String,
    name: json['name'] as String,
    exerciseCodes: List<String>.from(json['exerciseCodes'] as List),
    loadType: LoadType.parse(json['loadType'] as String),
    defaultIncrementKg: (json['defaultIncrementKg'] as num?)?.toDouble(),
    photos: List<String>.from(json['photos'] as List),
  );

  /// Stable ID, `E01`..`E15`.
  final String id;
  final String name;
  final List<String> exerciseCodes;
  final LoadType loadType;
  final double? defaultIncrementKg;

  /// File names of the original photos (not bundled yet).
  final List<String> photos;

  /// Front view of the machine, without a person.
  String get artAsset => 'assets/equipment_art/$id.svg';
}

class Exercise {
  const Exercise({
    required this.code,
    required this.name,
    required this.equipmentId,
    required this.note,
    required this.kind,
    this.loadTypeOverride,
    this.primary = const [],
    this.secondary = const [],
  });

  factory Exercise.fromJson(Map<String, dynamic> json) => Exercise(
    code: json['code'] as String,
    name: json['name'] as String,
    equipmentId: json['equipmentId'] as String,
    note: json['note'] as String,
    kind: ExerciseKind.parse(json['kind'] as String),
    loadTypeOverride: json['loadTypeOverride'] == null
        ? null
        : LoadType.parse(json['loadTypeOverride'] as String),
    primary: _muscles(json, 'primary'),
    secondary: _muscles(json, 'secondary'),
  );

  static List<core.Muscle> _muscles(Map<String, dynamic> json, String key) => [
    for (final m in ((json['muscles'] as Map?)?[key] as List?) ?? const [])
      core.Muscle.values.byName(m as String),
  ];

  /// Fixed three-digit code, `001`..`069`. Never changes.
  final String code;
  final String name;
  final String equipmentId;
  final String note;
  final ExerciseKind kind;
  final LoadType? loadTypeOverride;

  /// Trained muscles (spec 4.3).
  final List<core.Muscle> primary;
  final List<core.Muscle> secondary;

  core.ExerciseMuscles get muscles => core.ExerciseMuscles(
    exerciseCode: code,
    primary: primary,
    secondary: secondary,
  );

  /// Side view of a person doing the exercise.
  String get illustrationAsset => 'assets/exercises/$code.svg';

  /// The same picture as keyframes (tools/illustrations/animate.mjs).
  String get motionAsset => 'assets/motion/$code.json';
}

class Catalog {
  Catalog({required this.equipment, required this.exercises})
    : _equipmentById = {for (final e in equipment) e.id: e},
      _exerciseByCode = {for (final e in exercises) e.code: e};

  final List<Equipment> equipment;
  final List<Exercise> exercises;
  final Map<String, Equipment> _equipmentById;
  final Map<String, Exercise> _exerciseByCode;

  Equipment? equipmentById(String id) => _equipmentById[id];
  Exercise? exerciseByCode(String code) => _exerciseByCode[code];

  List<Exercise> exercisesOf(String equipmentId) =>
      exercises.where((e) => e.equipmentId == equipmentId).toList();

  LoadType loadTypeOf(Exercise exercise) =>
      exercise.loadTypeOverride ??
      _equipmentById[exercise.equipmentId]!.loadType;

  /// Matches exercises by code prefix, or by name/equipment name substring
  /// (case-insensitive).
  List<Exercise> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return exercises.where((e) {
      if (e.code.startsWith(q)) return true;
      if (e.name.toLowerCase().contains(q)) return true;
      final equipmentName = _equipmentById[e.equipmentId]?.name ?? '';
      return equipmentName.toLowerCase().contains(q);
    }).toList();
  }
}
