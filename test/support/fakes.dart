import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/widgets/rolling_number.dart';
import 'package:gymtracker/data/app_updates.dart';
import 'package:gymtracker/data/body_weight_repository.dart';
import 'package:gymtracker/data/session_repository.dart';
import 'package:gymtracker/domain/body_weight.dart';
import 'package:gymtracker/domain/program.dart';
import 'package:gymtracker/domain/session.dart';

/// Records writes instead of sending them to Firestore.
class FakeSessionRepository implements SessionRepository {
  FakeSessionRepository({this.history = const {}, this.todayCardio = const {}});

  /// Cardio codes already logged today, returned by [watchCardioCodes].
  final Set<String> todayCardio;
  final resets = <String>[];

  /// Previous sets per exercise code, returned by [lastSessionSets].
  final Map<String, List<LoggedSet>> history;

  final logged = <String, List<SetEntry>>{};
  final started = <String>[];
  final finished = <String>[];
  final cardio = <String, int>{};
  final deleted = <String>[];
  final skipped = <String>{};
  final swaps = <String, String>{};
  final days = <String>[];

  @override
  Future<List<LoggedSet>> lastSessionSets(
    String uid,
    String exerciseCode, {
    required String excludeSessionId,
  }) async => history[exerciseCode] ?? const [];

  @override
  void logExercise(
    String uid, {
    required String sessionId,
    required String date,
    required String exerciseCode,
    required List<SetEntry> sets,
    required DateTime now,
  }) => logged[exerciseCode] = sets;

  @override
  void startSession(
    String uid, {
    required String sessionId,
    required String date,
    required String dayId,
    required String title,
    required String? dayType,
    required DateTime now,
  }) {
    started.add(sessionId);
    days.add(dayId);
  }

  @override
  void changeDay(
    String uid, {
    required String sessionId,
    required String dayId,
    required String title,
    required String? dayType,
  }) => days.add(dayId);

  String? currentEquipment;

  @override
  void setCurrentEquipment(String uid, String sessionId, String equipmentId) =>
      currentEquipment = equipmentId;

  @override
  void setSkipped(
    String uid,
    String sessionId,
    Iterable<String> codes, {
    required bool skipped,
  }) => skipped ? this.skipped.addAll(codes) : this.skipped.removeAll(codes);

  @override
  void setSwap(String uid, String sessionId, String from, String? to) =>
      to == null ? swaps.remove(from) : swaps[from] = to;

  /// Added exercises in the order they were added ("Tambah latihan").
  final extras = <String, ProgramExercise>{};

  @override
  void addExtra(
    String uid,
    String sessionId,
    ProgramExercise target,
    DateTime now,
  ) => extras[target.exerciseCode] = target;

  @override
  void removeExtra(String uid, String sessionId, String code) =>
      extras.remove(code);

  @override
  void deleteExercise(
    String uid, {
    required String sessionId,
    required String exerciseCode,
    required Iterable<int> setNumbers,
  }) {
    deleted.add(exerciseCode);
    logged.remove(exerciseCode);
  }

  /// Sessions, sets and cardio the history screens read.
  List<SessionInfo> sessions = const [];
  List<LoggedSet> sets = const [];
  List<CardioEntry> cardioEntries = const [];

  @override
  Stream<SessionInfo?> watchSession(String uid, String sessionId) =>
      Stream.value(sessions.where((s) => s.id == sessionId).firstOrNull);

  @override
  Stream<List<LoggedSet>> watchSessionSets(String uid, String sessionId) =>
      Stream.value([
        for (final s in sets)
          if (s.sessionId == sessionId) s,
      ]);

  @override
  Stream<List<LoggedSet>> watchExerciseSets(String uid, String exerciseCode) =>
      Stream.value(
        [
          for (final s in sets)
            if (s.exerciseCode == exerciseCode) s,
        ]..sort((a, b) => a.date.compareTo(b.date)),
      );

  @override
  Stream<List<CardioEntry>> watchSessionCardio(String uid, String sessionId) =>
      Stream.value([
        for (final c in cardioEntries)
          if (c.sessionId == sessionId) c,
      ]);

  @override
  Stream<List<CardioEntry>> watchCardioSince(String uid, String date) =>
      Stream.value([
        for (final c in cardioEntries)
          if (c.date.compareTo(date) >= 0) c,
      ]);

  @override
  Stream<Set<String>> watchCardioCodes(String uid, String sessionId) =>
      Stream.value(todayCardio);

  @override
  void resetSession(
    String uid, {
    required String sessionId,
    required Iterable<LoggedSet> sets,
    required Iterable<String> cardioCodes,
  }) => resets.add(sessionId);

  @override
  void finishSession(String uid, String sessionId, DateTime now) =>
      finished.add(sessionId);

  /// 'pause' and e.g. 'resume 90'.
  final pauses = <String>[];

  @override
  void pauseSession(String uid, String sessionId, DateTime now) =>
      pauses.add('pause');

  @override
  void resumeSession(
    String uid,
    String sessionId, {
    required int pausedSeconds,
  }) => pauses.add('resume $pausedSeconds');

  RunningRest? runningRest;

  /// (rest, over-rest) in seconds.
  final rests = <(int, int)>[];

  @override
  void saveRunningRest(String uid, String sessionId, RunningRest rest) =>
      runningRest = rest;

  @override
  void addRest(
    String uid,
    String sessionId, {
    required int restSeconds,
    required int overRestSeconds,
  }) {
    runningRest = null;
    rests.add((restSeconds, overRestSeconds));
  }

  final restDays = <String>[];

  @override
  void markRestDay(String uid, String date) => restDays.add(date);

  @override
  void logCardio(
    String uid, {
    required String sessionId,
    required String date,
    required String exerciseCode,
    required int minutes,
    double? incline,
    double? speedKmh,
  }) => cardio[exerciseCode] = minutes;

  @override
  Stream<List<SessionInfo>> watchRecentSessions(String uid, {int limit = 14}) =>
      Stream.value(sessions.take(limit).toList());

  @override
  Stream<List<LoggedSet>> watchSetsSince(String uid, String date) =>
      Stream.value([
        for (final s in sets)
          if (s.date.compareTo(date) >= 0) s,
      ]);
}

/// Keeps body-weight entries in memory, newest first.
class FakeBodyWeightRepository implements BodyWeightRepository {
  FakeBodyWeightRepository([List<BodyWeightEntry> entries = const []])
    : entries = [...entries];

  final List<BodyWeightEntry> entries;

  /// Makes [watch] fail, like a missing index or a rules error.
  bool failWatch = false;
  final _changes = StreamController<List<BodyWeightEntry>>.broadcast();

  List<BodyWeightEntry> get _sorted =>
      [...entries]..sort((a, b) => b.date.compareTo(a.date));

  @override
  Stream<List<BodyWeightEntry>> watch(String uid, {int limit = 180}) async* {
    if (failWatch) throw StateError('failed-precondition');
    yield _sorted;
    yield* _changes.stream;
  }

  @override
  void save(String uid, String date, double weightKg) {
    entries
      ..removeWhere((e) => e.date == date)
      ..add(
        BodyWeightEntry(date: date, weightKg: BodyWeightEntry.round(weightKg)),
      );
    _changes.add(_sorted);
  }

  @override
  void delete(String uid, String date) {
    entries.removeWhere((e) => e.date == date);
    _changes.add(_sorted);
  }
}

/// A [RollingNumber] showing [text]; its digits are separate glyphs.
Finder findNumber(String text) => find.byWidgetPredicate(
  (w) => w is RollingNumber && w.text == text,
  description: 'RollingNumber "$text"',
);

/// Offers version 1.2.0; the test drives the download.
class FakeAppUpdates extends AppUpdates {
  final postponed = <String>[];
  int installed = 0;
  late ValueChanged<double> progress;
  final _file = Completer<File>();

  void finish() => _file.complete(File('gym-tracker.apk'));

  @override
  Future<String?> installedVersion() async => '1.1.0';
  @override
  Future<AppRelease?> checkQuietly() async => AppRelease(
    version: '1.2.0',
    notes: const ['• Rest timer in the status bar', '• Pick any machine'],
    url: Uri.parse('https://example.com'),
    sizeBytes: 66000000,
  );
  @override
  Future<void> remindLater(AppRelease release) async =>
      postponed.add(release.version);
  @override
  Future<File> download(
    AppRelease release, {
    required ValueChanged<double> onProgress,
    required DownloadCancel cancel,
  }) {
    progress = onProgress;
    return _file.future;
  }

  @override
  Future<void> install(File apk) async => installed++;
}
