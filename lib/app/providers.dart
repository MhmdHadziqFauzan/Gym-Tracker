import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../data/auth_repository.dart';
import '../data/body_weight_repository.dart';
import '../data/backup_repository.dart';
import '../data/first_run.dart';
import '../data/nutrition_repository.dart';
import '../data/seed_repository.dart';
import '../data/session_repository.dart';
import '../data/user_repository.dart';
import '../domain/body_weight.dart';
import '../domain/catalog.dart';
import '../domain/format.dart';
import '../domain/program.dart';
import '../domain/session.dart';
import '../src/rust/api/insights.dart' as insights;
import '../src/rust/api/model.dart' as core;
import '../src/rust/api/session.dart' as picker;
import '../src/rust/api/stats.dart' as stats;

/// Read from the phone in main.dart, before the first screen.
final firstRunProvider = Provider<FirstRun>(
  (ref) => FirstRun(welcomeSeen: true),
);

final seedRepositoryProvider = Provider<SeedRepository>(
  (ref) => SeedRepository(rootBundle),
);

final catalogProvider = FutureProvider<Catalog>(
  (ref) => ref.watch(seedRepositoryProvider).loadCatalog(),
);

final programSeedProvider = FutureProvider<ProgramSeed>(
  (ref) => ref.watch(seedRepositoryProvider).loadProgram(),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(FirebaseAuth.instance, GoogleSignIn.instance),
);

/// Signed-in user, re-emitted on profile changes (display name).
final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).userChanges(),
);

final userRepositoryProvider = Provider<UserRepository>(
  (ref) => UserRepository(FirebaseFirestore.instance),
);

/// The current date. A provider so tests can pin it.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final uidProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider.select((user) => user.value?.uid)),
);

/// The program of the signed-in user, live from Firestore (cache first, so
/// it also works offline). `null` when signed out.
final programProvider = StreamProvider<ProgramSnapshot?>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(userRepositoryProvider).watchProgram(uid);
});

final sessionRepositoryProvider = Provider<SessionRepository>(
  (ref) => SessionRepository(FirebaseFirestore.instance),
);

final userSettingsProvider = StreamProvider<UserSettings>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const UserSettings());
  return ref.watch(userRepositoryProvider).watchSettings(uid);
});

/// Today's session ID: the date (one session per day, spec 5.2).
final todaySessionIdProvider = Provider<String>(
  (ref) => formatIsoDate(ref.watch(clockProvider)()),
);

/// The latest sessions, newest first.
final recentSessionsProvider = StreamProvider<List<SessionInfo>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(sessionRepositoryProvider).watchRecentSessions(uid);
});

/// Sets of the last 4 weeks: the home report, the week strip and the sets
/// of today's session all come from this one listener.
final recentSetsProvider = StreamProvider<List<LoggedSet>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  final today = ref.watch(clockProvider)();
  final since = formatIsoDate(
    mondayOf(today).subtract(const Duration(days: 21)),
  );
  return ref.watch(sessionRepositoryProvider).watchSetsSince(uid, since);
});

/// Exercise codes already logged in today's session.
final todayDoneCodesProvider = Provider<Set<String>>((ref) {
  final id = ref.watch(todaySessionIdProvider);
  final sets = ref.watch(recentSetsProvider).value ?? const [];
  return {
    for (final s in sets)
      if (s.sessionId == id) s.exerciseCode,
  };
});

/// Treadmill codes logged in today's session.
final todayCardioCodesProvider = StreamProvider<Set<String>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const {});
  return ref
      .watch(sessionRepositoryProvider)
      .watchCardioCodes(uid, ref.watch(todaySessionIdProvider));
});

/// Today's session document, if it was started.
final todaySessionProvider = Provider<SessionInfo?>((ref) {
  final id = ref.watch(todaySessionIdProvider);
  final sessions = ref.watch(recentSessionsProvider).value ?? const [];
  for (final s in sessions) {
    if (s.id == id) return s;
  }
  return null;
});

/// Sets of today's session.
final todaySetsProvider = Provider<List<LoggedSet>>((ref) {
  final id = ref.watch(todaySessionIdProvider);
  final sets = ref.watch(recentSetsProvider).value ?? const [];
  return [
    for (final s in sets)
      if (s.sessionId == id) s,
  ];
});

/// The program day picked for today's session, once it was started.
final sessionDayProvider = Provider<ProgramDay?>((ref) {
  final session = ref.watch(todaySessionProvider);
  final program = ref.watch(programProvider).value;
  if (session == null || program == null) return null;
  return program.byId(session.dayId);
});

/// Recommended day type for today, from the sessions before today
/// (owner, 2026-12-24: Push → Pull → Full Body, A/B alternate).
final daySuggestionProvider = Provider<core.DaySuggestion>((ref) {
  final today = ref.watch(todaySessionIdProvider);
  final sessions = ref.watch(recentSessionsProvider).value ?? const [];
  return picker.suggestDay(
    history: [
      for (final s in sessions)
        if (s.date.compareTo(today) < 0)
          if (s.kind case final kind?)
            core.DayPick(dayType: kind.coreType, variant: s.variant),
    ],
  );
});

// ------------------------------------------------------------ history (M4)

/// How many sessions the history list shows; "Muat lebih banyak" adds a page.
class HistoryLimit extends Notifier<int> {
  static const page = 30;

  @override
  int build() => page;

  void more() => state += page;
}

final historyLimitProvider = NotifierProvider<HistoryLimit, int>(
  HistoryLimit.new,
);

/// Sessions for the history list, newest first.
final historySessionsProvider = StreamProvider<List<SessionInfo>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref
      .watch(sessionRepositoryProvider)
      .watchRecentSessions(uid, limit: ref.watch(historyLimitProvider));
});

/// Oldest date in the history list: sets and cardio are loaded from there.
final _historySinceProvider = Provider<String?>((ref) {
  final sessions = ref.watch(historySessionsProvider).value ?? const [];
  return sessions.isEmpty ? null : sessions.last.date;
});

final historySetsProvider = StreamProvider<List<LoggedSet>>((ref) {
  final uid = ref.watch(uidProvider);
  final since = ref.watch(_historySinceProvider);
  if (uid == null || since == null) return Stream.value(const []);
  return ref.watch(sessionRepositoryProvider).watchSetsSince(uid, since);
});

final historyCardioProvider = StreamProvider<List<CardioEntry>>((ref) {
  final uid = ref.watch(uidProvider);
  final since = ref.watch(_historySinceProvider);
  if (uid == null || since == null) return Stream.value(const []);
  return ref.watch(sessionRepositoryProvider).watchCardioSince(uid, since);
});

/// One session for the detail screen; `null` when it does not exist.
final sessionByIdProvider = StreamProvider.family<SessionInfo?, String>((
  ref,
  id,
) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(sessionRepositoryProvider).watchSession(uid, id);
});

final sessionSetsProvider = StreamProvider.family<List<LoggedSet>, String>((
  ref,
  id,
) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(sessionRepositoryProvider).watchSessionSets(uid, id);
});

final sessionCardioProvider = StreamProvider.family<List<CardioEntry>, String>((
  ref,
  id,
) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(sessionRepositoryProvider).watchSessionCardio(uid, id);
});

// ----------------------------------------------------------- progress (M5)

/// Every session, newest first (one small document each).
final allSessionsProvider = StreamProvider<List<SessionInfo>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref
      .watch(sessionRepositoryProvider)
      .watchRecentSessions(uid, limit: 2000);
});

/// Sets of the last 52 weeks. Bounded, so opening Progress stays well inside
/// the free Firestore quota.
final yearSetsProvider = StreamProvider<List<LoggedSet>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  final monday = mondayOf(ref.watch(clockProvider)());
  final since = formatIsoDate(
    DateTime(monday.year, monday.month, monday.day - 51 * 7),
  );
  return ref.watch(sessionRepositoryProvider).watchSetsSince(uid, since);
});

/// Sessions that count: finished, or with at least one set of the year.
final trainedSessionsProvider = Provider<List<SessionInfo>>((ref) {
  final withSets = {
    for (final s in ref.watch(yearSetsProvider).value ?? const <LoggedSet>[])
      s.sessionId,
  };
  return [
    for (final s
        in ref.watch(allSessionsProvider).value ?? const <SessionInfo>[])
      if (s.isFinished || withSets.contains(s.id)) s,
  ];
});

final _exerciseMusclesProvider = Provider<List<core.ExerciseMuscles>>(
  (ref) => [
    for (final e
        in ref.watch(catalogProvider).value?.exercises ?? const <Exercise>[])
      if (e.kind != ExerciseKind.cardio) e.muscles,
  ],
);

/// Recovery and 7-day sets per muscle, from the sets the home screen already
/// has.
final muscleReportProvider = Provider<List<core.MuscleLoad>>(
  (ref) => insights.muscleReport(
    sets: [
      for (final s
          in ref.watch(recentSetsProvider).value ?? const <LoggedSet>[])
        s.record,
    ],
    exercises: ref.watch(_exerciseMusclesProvider),
    today: ref.watch(todaySessionIdProvider),
  ),
);

/// 0..1 per program day: how rested its muscles are.
final dayReadinessProvider = Provider.family<double, String>((ref, dayId) {
  final day = ref.watch(programProvider).value?.byId(dayId);
  final catalog = ref.watch(catalogProvider).value;
  if (day == null || catalog == null) return 1;
  return insights.dayReadiness(
    loads: ref.watch(muscleReportProvider),
    day: [
      for (final e in day.exercises)
        ?catalog.exerciseByCode(e.exerciseCode)?.muscles,
    ],
  );
});

final consistencyProvider = Provider<core.Consistency>(
  (ref) => insights.consistency(
    dates: [for (final s in ref.watch(trainedSessionsProvider)) s.date],
    weeklyGoal:
        ref.watch(userSettingsProvider).value?.weeklyGoal ??
        UserSettings.defaultWeeklyGoal,
    today: ref.watch(todaySessionIdProvider),
  ),
);

final _yearRecordsProvider = Provider<List<core.SetRecord>>(
  (ref) => [
    for (final s in ref.watch(yearSetsProvider).value ?? const <LoggedSet>[])
      s.record,
  ],
);

/// Weight per exercise and progressive overload, latest trained first.
final overloadProvider = FutureProvider<List<core.OverloadEntry>>(
  (ref) => insights.overloadReport(sets: ref.watch(_yearRecordsProvider)),
);

final _trainedRecordsProvider = Provider<List<core.SessionRecord>>(
  (ref) => [
    for (final s in ref.watch(trainedSessionsProvider))
      core.SessionRecord(id: s.id, date: s.date),
  ],
);

/// Personal records, newest first.
final recordsProvider = FutureProvider<List<core.PersonalRecord>>(
  (ref) => insights.personalRecords(sets: ref.watch(_yearRecordsProvider)),
);

final badgesProvider = FutureProvider<List<core.Badge>>(
  (ref) => insights.badges(
    sessions: ref.watch(_trainedRecordsProvider),
    sets: ref.watch(_yearRecordsProvider),
    weeklyGoal:
        ref.watch(userSettingsProvider).value?.weeklyGoal ??
        UserSettings.defaultWeeklyGoal,
  ),
);

/// Sessions and volume per week, oldest first.
final weeksProvider = FutureProvider<List<core.WeekSummary>>(
  (ref) => stats.weeklySummary(
    sessions: ref.watch(_trainedRecordsProvider),
    sets: ref.watch(_yearRecordsProvider),
  ),
);

/// Every set of one exercise, oldest first.
final exerciseHistoryProvider = StreamProvider.family<List<LoggedSet>, String>((
  ref,
  code,
) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(sessionRepositoryProvider).watchExerciseSets(uid, code);
});

final exerciseSetsProvider = Provider.family<List<LoggedSet>, String>(
  (ref, code) => ref.watch(exerciseHistoryProvider(code)).value ?? const [],
);

final exerciseStatsProvider = FutureProvider.family<core.ExerciseStats, String>(
  (ref, code) => stats.exerciseStats(
    sets: [for (final s in ref.watch(exerciseSetsProvider(code))) s.record],
  ),
);

/// Best values before today: what a set has to beat to be a record.
final previousBestProvider = FutureProvider.family<core.ExerciseStats, String>((
  ref,
  code,
) {
  final today = ref.watch(todaySessionIdProvider);
  return stats.exerciseStats(
    sets: [
      for (final s in ref.watch(exerciseSetsProvider(code)))
        if (s.date.compareTo(today) < 0) s.record,
    ],
  );
});

// ------------------------------------------------------ nutrition, backup

final nutritionRepositoryProvider = Provider<NutritionRepository>(
  (ref) => NutritionRepository(FirebaseFirestore.instance),
);

final todayNutritionProvider = StreamProvider<NutritionDay>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const NutritionDay());
  return ref
      .watch(nutritionRepositoryProvider)
      .watchDay(uid, ref.watch(todaySessionIdProvider));
});

final backupRepositoryProvider = Provider<BackupRepository>(
  (ref) => BackupRepository(FirebaseFirestore.instance),
);

// -------------------------------------------------------- body weight (M4)

final bodyWeightRepositoryProvider = Provider<BodyWeightRepository>(
  (ref) => BodyWeightRepository(FirebaseFirestore.instance),
);

/// Body-weight entries, newest first.
final bodyWeightProvider = StreamProvider<List<BodyWeightEntry>>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(bodyWeightRepositoryProvider).watch(uid);
});

/// Trend of [bodyWeightProvider], computed in Rust (spec 6).
final weightTrendProvider = Provider<core.WeightTrend>((ref) {
  final entries = ref.watch(bodyWeightProvider).value ?? const [];
  return stats.weightTrend(
    entries: [
      for (final e in entries)
        core.WeightEntry(date: e.date, weightKg: e.weightKg),
    ],
  );
});
