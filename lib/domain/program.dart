/// Weekly training program (spec sections 3 and 5.2). The default comes from
/// `assets/seed/program.json` and is copied to Firestore on first sign-in;
/// after that Firestore is the source of truth and the user can edit it.
library;

import '../src/rust/api/model.dart' as core;

class ProgramExercise {
  const ProgramExercise({
    required this.exerciseCode,
    required this.sets,
    required this.repsMin,
    required this.repsMax,
    required this.restSeconds,
    this.note,
  });

  factory ProgramExercise.fromJson(Map<String, dynamic> json) =>
      ProgramExercise(
        exerciseCode: json['exerciseCode'] as String,
        sets: json['sets'] as int,
        repsMin: json['repsMin'] as int,
        repsMax: json['repsMax'] as int,
        restSeconds: json['restSeconds'] as int,
        note: json['note'] as String?,
      );

  final String exerciseCode;
  final int sets;
  final int repsMin;
  final int repsMax;
  final int restSeconds;

  /// Free text such as "per sisi".
  final String? note;

  ProgramExercise copyWith({
    int? sets,
    int? repsMin,
    int? repsMax,
    int? restSeconds,
  }) => ProgramExercise(
    exerciseCode: exerciseCode,
    sets: sets ?? this.sets,
    repsMin: repsMin ?? this.repsMin,
    repsMax: repsMax ?? this.repsMax,
    restSeconds: restSeconds ?? this.restSeconds,
    note: note,
  );

  /// "3 x 10-12", "3 x 10 per sisi".
  String get targetLabel {
    final reps = repsMin == repsMax ? '$repsMin' : '$repsMin-$repsMax';
    return ['$sets x $reps', ?note].join(' ');
  }

  Map<String, dynamic> toJson() => {
    'exerciseCode': exerciseCode,
    'sets': sets,
    'repsMin': repsMin,
    'repsMax': repsMax,
    'restSeconds': restSeconds,
    if (note != null) 'note': note,
  };
}

class TreadmillPlan {
  const TreadmillPlan({
    required this.exerciseCode,
    required this.minutes,
    this.incline,
    this.speedKmh,
  });

  factory TreadmillPlan.fromJson(Map<String, dynamic> json) => TreadmillPlan(
    exerciseCode: json['exerciseCode'] as String,
    minutes: json['minutes'] as int,
    incline: (json['incline'] as num?)?.toDouble(),
    speedKmh: (json['speedKmh'] as num?)?.toDouble(),
  );

  final String exerciseCode;
  final int minutes;
  final double? incline;
  final double? speedKmh;

  Map<String, dynamic> toJson() => {
    'exerciseCode': exerciseCode,
    'minutes': minutes,
    'incline': incline,
    'speedKmh': speedKmh,
  };
}

class ProgramDay {
  const ProgramDay({
    required this.dayId,
    required this.weekday,
    required this.title,
    required this.treadmill,
    required this.exercises,
  });

  factory ProgramDay.fromJson(Map<String, dynamic> json) => ProgramDay(
    dayId: json['dayId'] as String,
    weekday: json['weekday'] as int,
    title: (json['title'] as String?) ?? '',
    treadmill: json['treadmill'] == null
        ? null
        : TreadmillPlan.fromJson(json['treadmill'] as Map<String, dynamic>),
    exercises: [
      for (final e in json['exercises'] as List)
        ProgramExercise.fromJson(e as Map<String, dynamic>),
    ],
  );

  ProgramDay copyWith({
    List<ProgramExercise>? exercises,
    TreadmillPlan? Function()? treadmill,
  }) => ProgramDay(
    dayId: dayId,
    weekday: weekday,
    title: title,
    treadmill: treadmill == null ? this.treadmill : treadmill(),
    exercises: exercises ?? this.exercises,
  );

  /// `mon`..`sun`, and `leg` for Leg Day.
  final String dayId;

  /// Sort order. 1 = Senin ... 7 = Minggu (same as [DateTime.weekday]) for
  /// the days of the original weekly plan; 8 for Leg Day, which has no
  /// weekday (2026-12-24). Since M3 the user picks the day type, so this
  /// only orders the days.
  final int weekday;

  /// Empty for a rest day.
  final String title;
  final TreadmillPlan? treadmill;
  final List<ProgramExercise> exercises;

  bool get isRestDay => title.isEmpty && exercises.isEmpty && treadmill == null;

  /// Push / Pull / Leg Day / Full Body, read from the title ("Push A");
  /// `null` for the rest and cardio days, which are not in the day picker.
  DayKind? get kind => DayKind.ofTitle(title);

  /// "A" or "B" for Push and Pull, empty otherwise.
  String get variant {
    final k = kind;
    final parts = title.trim().split(RegExp(r'\s+'));
    return k == null || !k.hasVariants || parts.length < 2 ? '' : parts.last;
  }

  /// Firestore document body (the document ID is [dayId]).
  Map<String, dynamic> toFirestore() => {
    'weekday': weekday,
    'title': title,
    'treadmill': treadmill?.toJson(),
    'exercises': [for (final e in exercises) e.toJson()],
  };

  static String dayIdForWeekday(int weekday) =>
      const ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'][weekday - 1];

  static String weekdayName(int weekday) => const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ][weekday - 1];
}

/// Training day type, picked by the user each session (owner, 2026-12-24;
/// Leg added at the owner's review the same day).
enum DayKind {
  fullBody('full_body', 'Full Body', 'assets/icons/day_full_body.svg'),
  push('push', 'Push', 'assets/icons/day_push.svg'),
  pull('pull', 'Pull', 'assets/icons/day_pull.svg'),
  leg('leg', 'Leg Day', 'assets/icons/day_leg.svg');

  const DayKind(this.id, this.label, this.iconAsset);

  /// Stored in `sessions.dayType`.
  final String id;
  final String label;
  final String iconAsset;

  /// Push and Pull come as A and B; Leg Day and Full Body have one day.
  bool get hasVariants => this == push || this == pull;

  core.DayType get coreType => switch (this) {
    fullBody => core.DayType.fullBody,
    push => core.DayType.push,
    pull => core.DayType.pull,
    leg => core.DayType.leg,
  };

  static DayKind ofCore(core.DayType type) => switch (type) {
    core.DayType.fullBody => fullBody,
    core.DayType.push => push,
    core.DayType.pull => pull,
    core.DayType.leg => leg,
  };

  static DayKind? ofId(String? id) =>
      values.where((k) => k.id == id).firstOrNull;

  /// "Full Body", "Push A", "Pull B", "Leg Day" → kind; anything else →
  /// `null`.
  static DayKind? ofTitle(String title) {
    final t = title.trim().toLowerCase();
    if (t.startsWith('full body')) return fullBody;
    if (t.startsWith('push')) return push;
    if (t.startsWith('pull')) return pull;
    if (t.startsWith('leg')) return leg;
    return null;
  }
}

/// Content of `assets/seed/program.json`.
class ProgramSeed {
  const ProgramSeed({
    required this.seedVersion,
    required this.defaultSettings,
    required this.days,
  });

  factory ProgramSeed.fromJson(Map<String, dynamic> json) => ProgramSeed(
    seedVersion: json['seedVersion'] as int,
    defaultSettings: Map<String, dynamic>.from(json['defaultSettings'] as Map),
    days: [
      for (final d in json['days'] as List)
        ProgramDay.fromJson(d as Map<String, dynamic>),
    ],
  );

  final int seedVersion;
  final Map<String, dynamic> defaultSettings;
  final List<ProgramDay> days;
}
