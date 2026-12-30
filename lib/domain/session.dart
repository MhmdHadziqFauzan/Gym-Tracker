/// Training sessions and logged sets (spec 5.2).
library;

import '../src/rust/api/model.dart' as core;
import 'format.dart';
import 'program.dart';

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

  core.SetRecord get record => core.SetRecord(
    sessionId: sessionId,
    date: date,
    exerciseCode: exerciseCode,
    setNumber: setNumber,
    weightKg: weightKg,
    reps: reps,
  );
}

/// A treadmill / cardio entry in `users/{uid}/cardio` (spec 5.2).
class CardioEntry {
  const CardioEntry({
    required this.date,
    required this.exerciseCode,
    required this.minutes,
    this.sessionId,
    this.incline,
    this.speedKmh,
    this.distanceKm,
  });

  factory CardioEntry.fromJson(Map<String, dynamic> json) => CardioEntry(
    sessionId: json['sessionId'] as String?,
    date: json['date'] as String,
    exerciseCode: json['exerciseCode'] as String,
    minutes: (json['minutes'] as num).toInt(),
    incline: (json['incline'] as num?)?.toDouble(),
    speedKmh: (json['speedKmh'] as num?)?.toDouble(),
    distanceKm: (json['distanceKm'] as num?)?.toDouble(),
  );

  final String? sessionId;

  /// `YYYY-MM-DD`.
  final String date;
  final String exerciseCode;
  final int minutes;
  final double? incline;
  final double? speedKmh;
  final double? distanceKm;

  /// The distance typed in, or speed x time when only the speed is known.
  double? get distanceOrEstimateKm =>
      distanceKm ?? (speedKmh == null ? null : speedKmh! * minutes / 60);
}

/// A rest that is running, kept in the session document so it is still
/// counted when the phone closed the app (owner, 2026-12-30).
class RunningRest {
  const RunningRest({
    required this.startedAt,
    required this.endsAt,
    required this.next,
  });

  /// `null` for anything that is not a rest.
  static RunningRest? fromJson(Object? json) => switch (json) {
    {'startedAt': final num start, 'endsAt': final num end} => RunningRest(
      startedAt: DateTime.fromMillisecondsSinceEpoch(start.toInt()),
      endsAt: DateTime.fromMillisecondsSinceEpoch(end.toInt()),
      next: json['next'] as String? ?? 'next set',
    ),
    _ => null,
  };

  final DateTime startedAt;
  final DateTime endsAt;
  final String next;

  Map<String, Object?> toJson() => {
    'startedAt': startedAt.millisecondsSinceEpoch,
    'endsAt': endsAt.millisecondsSinceEpoch,
    'next': next,
  };
}

/// A document in `users/{uid}/sessions`. The ID is the date (one session per
/// day), so a session can be resumed after closing the app.
class SessionInfo {
  const SessionInfo({
    required this.id,
    required this.date,
    required this.dayId,
    required this.title,
    this.dayType,
    this.startedAt,
    this.finishedAt,
    this.pausedAt,
    this.pausedSeconds = 0,
    this.restSeconds,
    this.overRestSeconds = 0,
    this.runningRest,
    this.skipped = const {},
    this.swaps = const {},
    this.extras = const [],
    this.currentEquipment,
  });

  factory SessionInfo.fromJson(String id, Map<String, dynamic> json) =>
      SessionInfo(
        id: id,
        date: json['date'] as String,
        dayId: (json['dayId'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        dayType: json['dayType'] as String?,
        startedAt: json['startedAt'] as DateTime?,
        finishedAt: json['finishedAt'] as DateTime?,
        pausedAt: json['pausedAt'] as DateTime?,
        pausedSeconds: (json['pausedSeconds'] as num?)?.toInt() ?? 0,
        restSeconds: (json['restSeconds'] as num?)?.toInt(),
        overRestSeconds: (json['overRestSeconds'] as num?)?.toInt() ?? 0,
        runningRest: RunningRest.fromJson(json['rest']),
        skipped: {
          for (final c in (json['skipped'] as List?) ?? const []) c as String,
        },
        swaps: {
          for (final e in ((json['swaps'] as Map?) ?? const {}).entries)
            e.key as String: e.value as String,
        },
        extras: _extrasFromJson(json['extras'] as Map?),
        currentEquipment: json['currentEquipment'] as String?,
      );

  /// `extras.{code}` = target + `addedAt` (ms), in the order they were added.
  static List<ProgramExercise> _extrasFromJson(Map? json) {
    final entries = [
      for (final e in (json ?? const {}).entries)
        (
          ((e.value as Map)['addedAt'] as num?) ?? 0,
          ProgramExercise.fromJson({
            ...Map<String, dynamic>.from(e.value as Map),
            'exerciseCode': e.key as String,
          }),
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, x) in entries) x];
  }

  final String id;
  final String date;
  final String dayId;

  /// Copy of the program day title, for the history list.
  final String title;

  /// [DayKind.id] picked for this session (since 2026-12-24). Older sessions
  /// only have the title.
  final String? dayType;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  /// Set while the workout time is paused (owner, 2026-12-29).
  final DateTime? pausedAt;

  /// Length of the pauses that are over.
  final int pausedSeconds;

  /// Rest between sets, up to the planned end. `null` before 1.2.0, when it
  /// was not counted.
  final int? restSeconds;

  /// Over-rest: rest beyond the planned end, until the next training.
  final int overRestSeconds;
  final RunningRest? runningRest;

  /// Exercise codes skipped in this session.
  final Set<String> skipped;

  /// Variation swaps for this session only: program code → done instead.
  final Map<String, String> swaps;

  /// Exercises added during this session ("Tambah latihan", owner
  /// 2026-12-24), done after the program's, in the order they were added.
  final List<ProgramExercise> extras;

  /// Machine picked last (owner, 2026-12-29): "Continue workout" opens it
  /// again while it has open exercises.
  final String? currentEquipment;

  /// [dayType], day ID of a day marked as rest day.
  static const restDay = 'rest';

  bool get isRest => dayType == restDay;
  bool get isFinished => finishedAt != null;
  bool get isPaused => pausedAt != null && !isFinished;

  /// Length of all pauses, with the running one.
  int pausedSecondsAt(DateTime now) =>
      pausedSeconds + (isPaused ? now.difference(pausedAt!).inSeconds : 0);

  /// Workout time without the pauses, up to the finish or [now]; `null`
  /// without a start.
  Duration? workoutTime(DateTime now) {
    final start = startedAt;
    if (start == null) return null;
    final time =
        (finishedAt ?? pausedAt ?? now).difference(start) -
        Duration(seconds: pausedSeconds);
    return time.isNegative ? Duration.zero : time;
  }

  DayKind? get kind => DayKind.ofId(dayType) ?? DayKind.ofTitle(title);

  /// "A"/"B" for Push and Pull, from the title.
  String get variant {
    final k = kind;
    final parts = title.trim().split(RegExp(r'\s+'));
    return k == null || !k.hasVariants || parts.length < 2 ? '' : parts.last;
  }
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

/// Where the time of a finished workout went (owner, 2026-12-30). Machines
/// are training, the treadmill is cardio.
class TimeSplit {
  const TimeSplit._({
    required this.total,
    required this.paused,
    required this.rest,
    required this.overRest,
    required this.net,
    required this.cardio,
  });

  /// `null` while the workout is not finished.
  static TimeSplit? of(SessionInfo session, {required int cardioMinutes}) {
    final start = session.startedAt, end = session.finishedAt;
    if (start == null || end == null || end.isBefore(start)) return null;
    final total = end.difference(start);
    final paused = Duration(seconds: session.pausedSeconds);
    final rest = session.restSeconds == null
        ? null
        : Duration(seconds: session.restSeconds!);
    final overRest = Duration(seconds: session.overRestSeconds);
    final left = total - paused - (rest ?? Duration.zero) - overRest;
    final net = left.isNegative ? Duration.zero : left;
    // The minutes are typed in, so they may be more than there was.
    final cardio = Duration(minutes: cardioMinutes);
    return TimeSplit._(
      total: total,
      paused: paused,
      rest: rest,
      overRest: overRest,
      net: net,
      cardio: cardio > net ? net : cardio,
    );
  }

  final Duration total;
  final Duration paused;

  /// `null` when it was not counted (before 1.2.0).
  final Duration? rest;
  final Duration overRest;

  /// Without rest and pauses.
  final Duration net;
  final Duration cardio;
  Duration get training => net - cardio;

  /// Training to cardio, "2 : 1" or "1 : 1.5"; `null` without one of them.
  String? get ratio {
    final a = training.inSeconds, b = cardio.inSeconds;
    if (a == 0 || b == 0) return null;
    String times(double x) => formatNumber(x, maxDecimals: 1);
    return a >= b ? '${times(a / b)} : 1' : '1 : ${times(b / a)}';
  }
}

/// One session of the history list: its sets report and its treadmill.
class HistoryEntry {
  HistoryEntry(this.report, this.cardio);

  final SessionReport report;
  final List<CardioEntry> cardio;

  SessionInfo get session => report.session;

  int get cardioMinutes => cardio.fold(0, (sum, c) => sum + c.minutes);

  TimeSplit? get time => TimeSplit.of(session, cardioMinutes: cardioMinutes);

  /// From start to finish without pauses, `null` while unfinished.
  int? get durationMinutes => session.finishedAt == null
      ? null
      : session.workoutTime(session.finishedAt!)?.inMinutes;

  /// Sessions with nothing logged (opened and closed, or reset) stay out.
  bool get hasContent =>
      report.setCount > 0 || cardio.isNotEmpty || session.isFinished;

  /// Entries for [sessions] (newest first) with content.
  static List<HistoryEntry> build(
    List<SessionInfo> sessions,
    List<LoggedSet> sets,
    List<CardioEntry> cardio,
  ) {
    final cardioBySession = <String, List<CardioEntry>>{};
    for (final c in cardio) {
      if (c.sessionId case final id?) (cardioBySession[id] ??= []).add(c);
    }
    return [
      for (final report in SessionReport.build(sessions, sets))
        HistoryEntry(report, cardioBySession[report.session.id] ?? const []),
    ].where((e) => e.hasContent).toList();
  }
}

/// `users/{uid}.settings` (spec 5.2).
class UserSettings {
  const UserSettings({
    this.cycleStartDate,
    this.incrementOverrides = const {},
    this.dumbbellWeightsKg = const [],
    this.restSeconds,
    this.plateSizesKg = defaultPlates,
    this.weeklyGoal = defaultWeeklyGoal,
    this.proteinGoalG = 120,
    this.waterGoalMl = 2500,
    this.keepScreenOn = true,
    this.reminder,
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
      restSeconds: (json['restSeconds'] as num?)?.toInt(),
      plateSizesKg: [
        for (final w in (json['plateSizesKg'] as List?) ?? defaultPlates)
          (w as num).toDouble(),
      ],
      weeklyGoal: (json['weeklyGoal'] as num?)?.toInt() ?? defaultWeeklyGoal,
      proteinGoalG: (json['proteinGoalG'] as num?)?.toInt() ?? 120,
      waterGoalMl: (json['waterGoalMl'] as num?)?.toInt() ?? 2500,
      keepScreenOn: json['keepScreenOn'] as bool? ?? true,
      reminder: GymReminder.fromJson(json['reminder'] as Map?),
    );
  }

  /// Choices in Pengaturan (owner, 2026-12-23), next to a custom time
  /// (owner, 2026-12-29).
  static const restChoices = [60, 90, 120, 180];
  static const minRestSeconds = 10;
  static const maxRestSeconds = 900;

  static const defaultPlates = [2.5, 5.0, 10.0, 15.0, 20.0, 25.0];
  static const defaultWeeklyGoal = 4;

  final String? cycleStartDate;

  /// Weight step per equipment ID, overriding the catalog default.
  final Map<String, double> incrementOverrides;
  final List<double> dumbbellWeightsKg;

  /// Rest between sets for every exercise; `null` = the program's rest per
  /// exercise.
  final int? restSeconds;

  /// Plates in the gym, for the plates-per-side hint.
  final List<double> plateSizesKg;

  /// Workouts per week for the streak.
  final int weeklyGoal;
  final int proteinGoalG;
  final int waterGoalMl;

  /// Keep the display on during a workout.
  final bool keepScreenOn;

  /// Weekly gym reminder, `null` = off.
  final GymReminder? reminder;

  /// Rest timer length for an exercise whose program rest is [programRest].
  int restFor(int programRest) => restSeconds ?? programRest;
}

/// Notification on fixed weekdays at one time (`settings.reminder`).
class GymReminder {
  const GymReminder({
    required this.weekdays,
    required this.hour,
    required this.minute,
  });

  static GymReminder? fromJson(Map? json) {
    if (json == null) return null;
    return GymReminder(
      weekdays: {
        for (final d in (json['weekdays'] as List?) ?? const [])
          (d as num).toInt(),
      },
      hour: (json['hour'] as num?)?.toInt() ?? 17,
      minute: (json['minute'] as num?)?.toInt() ?? 0,
    );
  }

  /// 1 = Monday .. 7 = Sunday.
  final Set<int> weekdays;
  final int hour;
  final int minute;

  Map<String, Object> toJson() => {
    'weekdays': weekdays.toList()..sort(),
    'hour': hour,
    'minute': minute,
  };
}

/// Weight and reps of one set being entered.
class SetEntry {
  const SetEntry({this.weightKg, this.reps, this.rir});

  final double? weightKg;
  final int? reps;

  /// Reps in reserve, 0-4, optional.
  final int? rir;
}
