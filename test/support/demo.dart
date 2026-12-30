/// Made-up training data and fakes to run the whole app without Firebase:
/// for the screen tests and the README screenshots.
library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gymtracker/app/app.dart';
import 'package:gymtracker/app/launch_intro.dart';
import 'package:gymtracker/app/providers.dart';
import 'package:gymtracker/data/auth_repository.dart';
import 'package:gymtracker/data/first_run.dart';
import 'package:gymtracker/data/nutrition_repository.dart';
import 'package:gymtracker/data/rest_alerts.dart';
import 'package:gymtracker/data/seed_repository.dart';
import 'package:gymtracker/data/user_repository.dart';
import 'package:gymtracker/domain/body_weight.dart';
import 'package:gymtracker/domain/catalog.dart';
import 'package:gymtracker/domain/format.dart';
import 'package:gymtracker/domain/program.dart';
import 'package:gymtracker/domain/session.dart';
import 'package:gymtracker/features/session/rest_timer.dart';
import 'package:gymtracker/features/update/update_prompt.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

class _DemoUser implements User {
  @override
  String get uid => 'demo';
  @override
  String? get displayName => 'Demo';
  @override
  Object? noSuchMethod(Invocation invocation) => null;
}

class DemoAuth implements AuthRepository {
  DemoAuth({this.signedIn = true});

  final bool signedIn;
  @override
  User? get currentUser => signedIn ? _DemoUser() : null;
  @override
  Stream<User?> authStateChanges() => const Stream.empty();
  @override
  Stream<User?> userChanges() => const Stream.empty();
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records what the settings screens write.
class FakeUserRepository implements UserRepository {
  final settings = <Map<String, Object?>>[];
  final days = <(ProgramDay, bool)>[];

  @override
  void saveSettings(String uid, Map<String, Object?> changes) =>
      settings.add(changes);
  @override
  void saveRestSeconds(String uid, int? seconds) =>
      settings.add({'restSeconds': seconds});
  @override
  void saveDay(String uid, ProgramDay day, {bool edited = true}) =>
      days.add((day, edited));
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeNutritionRepository implements NutritionRepository {
  final added = <(int, int)>[];

  @override
  Stream<NutritionDay> watchDay(String uid, String date) =>
      Stream.value(const NutritionDay(proteinG: 85, waterMl: 1500));
  @override
  void add(String uid, String date, {int proteinG = 0, int waterMl = 0}) =>
      added.add((proteinG, waterMl));
}

/// Thursday evening.
final demoNow = DateTime(2026, 12, 24, 19, 5);

class Demo {
  Demo._(this.program, this.sessions, this.repo);

  final ProgramSeed program;
  final List<SessionInfo> sessions;
  final FakeSessionRepository repo;
  final users = FakeUserRepository();

  /// Plays the launch animation.
  bool intro = false;

  /// A phone that never opened the app when `welcomeSeen` is false.
  FirstRun firstRun = FirstRun(welcomeSeen: true);

  /// Set to offer an update on Today.
  FakeAppUpdates? updates;
  RestAlerts alerts = const NoRestAlerts();
  final nutrition = FakeNutritionRepository();
  final weights = FakeBodyWeightRepository([
    for (var w = 0; w < 10; w++)
      BodyWeightEntry(
        date: formatIsoDate(demoNow.subtract(Duration(days: 5 + 7 * w))),
        weightKg: BodyWeightEntry.round(78 + w * 0.55 + (w % 3) * 0.25),
      ),
  ]);

  /// Ten weeks, four workouts each, a little heavier every other week.
  /// [today] adds a session of today: `null`, 'started', 'paused',
  /// 'finished' or 'rest'.
  static Future<Demo> load({String? today}) async {
    final seed = SeedRepository(rootBundle);
    final catalog = await seed.loadCatalog();
    final program = await seed.loadProgram();
    final sessions = <SessionInfo>[];
    final sets = <LoggedSet>[];
    final cardio = <CardioEntry>[];

    void add(
      DateTime day,
      ProgramDay plan,
      int week, {
      bool finished = true,
      DateTime? pausedAt,
    }) {
      final id = formatIsoDate(day);
      final start = DateTime(day.year, day.month, day.day, 18);
      sessions.add(
        SessionInfo(
          id: id,
          date: id,
          dayId: plan.dayId,
          title: plan.title,
          dayType: plan.kind?.id,
          startedAt: start,
          finishedAt: finished
              ? start.add(Duration(minutes: 52 + week % 4 * 3))
              : null,
          pausedAt: pausedAt,
          pausedSeconds: finished ? 240 : 0,
          restSeconds: finished ? 14 * 60 : 0,
          overRestSeconds: finished ? 95 : 0,
        ),
      );
      if (!finished) return;
      var minute = 0;
      for (final e in plan.exercises) {
        if (catalog.exerciseByCode(e.exerciseCode)?.kind ==
            ExerciseKind.cardio) {
          cardio.add(
            CardioEntry(
              sessionId: id,
              date: id,
              exerciseCode: e.exerciseCode,
              minutes: 20,
              incline: 4,
              speedKmh: 5,
            ),
          );
          continue;
        }
        final base = 20.0 + int.parse(e.exerciseCode) % 5 * 5;
        for (var n = 1; n <= 3; n++) {
          sets.add(
            LoggedSet(
              sessionId: id,
              date: id,
              exerciseCode: e.exerciseCode,
              setNumber: n,
              // Some exercises end with a heavier top set.
              weightKg:
                  base +
                  (10 - week) ~/ 2 * 2.5 +
                  (n == 3 && int.parse(e.exerciseCode).isEven ? 5 : 0),
              reps: 12 - n - week % 2,
              performedAt: start.add(Duration(minutes: ++minute * 2)),
            ),
          );
        }
      }
    }

    final monday = DateTime(2026, 12, 21);
    ProgramDay plan(String id) => program.days.firstWhere((d) => d.dayId == id);
    if (today == 'rest') {
      final id = formatIsoDate(demoNow);
      sessions.add(
        SessionInfo(
          id: id,
          date: id,
          dayId: SessionInfo.restDay,
          title: 'Rest Day',
          dayType: SessionInfo.restDay,
        ),
      );
    } else if (today != null) {
      add(
        demoNow,
        plan('thu'),
        0,
        finished: today == 'finished',
        pausedAt: today == 'paused'
            ? demoNow.subtract(const Duration(minutes: 8, seconds: 4))
            : null,
      );
    }
    for (var week = 0; week < 10; week++) {
      for (final (offset, id) in const [
        (5, 'fri'),
        (3, 'thu'),
        (1, 'tue'),
        (0, 'mon'),
      ]) {
        final day = DateTime(2026, 12, monday.day - 7 * week + offset);
        if (formatIsoDate(day).compareTo(formatIsoDate(demoNow)) >= 0) continue;
        add(day, plan(id), week + 1);
      }
    }
    final last = <String, List<LoggedSet>>{};
    for (final s in sets) {
      final of = last[s.exerciseCode] ??= [];
      if (s.date != formatIsoDate(demoNow) &&
          (of.isEmpty || of.first.date == s.date)) {
        of.add(s);
      }
    }
    final repo = FakeSessionRepository(history: last)
      ..sessions = sessions
      ..sets = sets
      ..cardioEntries = cardio;
    return Demo._(program, sessions, repo);
  }

  Widget app(Key key, {bool signedIn = true}) => ProviderScope(
    key: key,
    retry: (_, _) => null,
    overrides: [
      authRepositoryProvider.overrideWithValue(DemoAuth(signedIn: signedIn)),
      uidProvider.overrideWithValue('demo'),
      launchIntroProvider.overrideWithValue(intro),
      firstRunProvider.overrideWithValue(firstRun),
      if (updates case final updates?) ...[
        appUpdatesProvider.overrideWithValue(updates),
        autoUpdateCheckProvider.overrideWithValue(true),
      ],
      clockProvider.overrideWithValue(() => demoNow),
      userRepositoryProvider.overrideWithValue(users),
      sessionRepositoryProvider.overrideWithValue(repo),
      bodyWeightRepositoryProvider.overrideWithValue(weights),
      nutritionRepositoryProvider.overrideWithValue(nutrition),
      restAlertsProvider.overrideWithValue(alerts),
      programProvider.overrideWith(
        (ref) => Stream.value(
          ProgramSnapshot(days: program.days, hasPendingWrites: false),
        ),
      ),
      userSettingsProvider.overrideWith(
        (ref) => Stream.value(UserSettings.fromJson(program.defaultSettings)),
      ),
    ],
    child: const GymTrackerApp(),
  );
}
