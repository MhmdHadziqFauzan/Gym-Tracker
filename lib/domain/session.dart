/// Training sessions and logged sets (spec 5.2).
library;

/// A set in `users/{uid}/sets`.
class LoggedSet {
  const LoggedSet({
    required this.sessionId,
    required this.date,
    required this.exerciseCode,
    required this.setNumber,
    this.weightKg,
    this.reps,
    this.rir,
    this.performedAt,
  });

  factory LoggedSet.fromJson(Map<String, dynamic> json) => LoggedSet(
    sessionId: json['sessionId'] as String,
    date: json['date'] as String,
    exerciseCode: json['exerciseCode'] as String,
    setNumber: (json['setNumber'] as num).toInt(),
    weightKg: (json['weightKg'] as num?)?.toDouble(),
    reps: (json['reps'] as num?)?.toInt(),
    rir: (json['rir'] as num?)?.toInt(),
    performedAt: json['performedAt'] as DateTime?,
  );

  final String sessionId;

  /// `YYYY-MM-DD`.
  final String date;
  final String exerciseCode;

  /// 1-based.
  final int setNumber;
  final double? weightKg;
  final int? reps;
  final int? rir;
  final DateTime? performedAt;

  /// Weight x reps, 0 when either is missing.
  double get volumeKg => (weightKg ?? 0) * (reps ?? 0);
}

/// A document in `users/{uid}/sessions`. The ID is the date (one session per
/// day), so a session can be resumed after closing the app.
class SessionInfo {
  const SessionInfo({
    required this.id,
    required this.date,
    required this.dayId,
    required this.title,
    this.startedAt,
    this.finishedAt,
  });

  factory SessionInfo.fromJson(String id, Map<String, dynamic> json) =>
      SessionInfo(
        id: id,
        date: json['date'] as String,
        dayId: (json['dayId'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        startedAt: json['startedAt'] as DateTime?,
        finishedAt: json['finishedAt'] as DateTime?,
      );

  final String id;
  final String date;
  final String dayId;

  /// Copy of the program day title, for the history list.
  final String title;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  bool get isFinished => finishedAt != null;
}

/// One entry of the "laporan" list on the home screen.
class SessionReport {
  SessionReport(this.session, List<LoggedSet> sets)
    : setCount = sets.length,
      exerciseCount = sets.map((s) => s.exerciseCode).toSet().length,
      volumeKg = sets.fold(0, (sum, s) => sum + s.volumeKg);

  final SessionInfo session;
  final int setCount;
  final int exerciseCount;
  final double volumeKg;

  /// Builds reports for [sessions], newest first, from all [sets] in range.
  static List<SessionReport> build(
    List<SessionInfo> sessions,
    List<LoggedSet> sets,
  ) {
    final bySession = <String, List<LoggedSet>>{};
    for (final s in sets) {
      (bySession[s.sessionId] ??= []).add(s);
    }
    return [
      for (final session in sessions)
        SessionReport(session, bySession[session.id] ?? const []),
    ];
  }
}

/// `users/{uid}.settings` (spec 5.2).
class UserSettings {
  const UserSettings({
    this.cycleStartDate,
    this.incrementOverrides = const {},
    this.dumbbellWeightsKg = const [],
  });

  factory UserSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const UserSettings();
    return UserSettings(
      cycleStartDate: json['cycleStartDate'] as String?,
      incrementOverrides: {
        for (final e in ((json['incrementOverrides'] as Map?) ?? {}).entries)
          e.key as String: (e.value as num).toDouble(),
      },
      dumbbellWeightsKg: [
        for (final w in (json['dumbbellWeightsKg'] as List?) ?? const [])
          (w as num).toDouble(),
      ],
    );
  }

  final String? cycleStartDate;

  /// Weight step per equipment ID, overriding the catalog default.
  final Map<String, double> incrementOverrides;
  final List<double> dumbbellWeightsKg;
}

/// Weight and reps of one set being entered.
class SetEntry {
  const SetEntry({this.weightKg, this.reps});

  final double? weightKg;
  final int? reps;
}
