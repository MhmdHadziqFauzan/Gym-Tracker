import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/program.dart';
import '../domain/session.dart';

/// Sessions, sets and cardio under `users/{uid}` (spec 5.2). Every write is
/// fire-and-forget with a client-side ID, so logging works offline and the
/// UI never waits for the server (spec 2.2).
class SessionRepository {
  SessionRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _sessions(String uid) =>
      _user(uid).collection('sessions');

  CollectionReference<Map<String, dynamic>> _sets(String uid) =>
      _user(uid).collection('sets');

  CollectionReference<Map<String, dynamic>> _cardio(String uid) =>
      _user(uid).collection('cardio');

  /// Newest first.
  Stream<List<SessionInfo>> watchRecentSessions(String uid, {int limit = 14}) =>
      _sessions(uid)
          .orderBy('date', descending: true)
          .limit(limit)
          .snapshots()
          .map(
            (q) => [
              for (final d in q.docs)
                SessionInfo.fromJson(d.id, _plain(d.data())),
            ],
          );

  /// Every set logged on or after [date] (`YYYY-MM-DD`).
  Stream<List<LoggedSet>> watchSetsSince(String uid, String date) => _sets(uid)
      .where('date', isGreaterThanOrEqualTo: date)
      .snapshots()
      .map(
        (q) => [for (final d in q.docs) LoggedSet.fromJson(_plain(d.data()))],
      );

  /// One session document, `null` once it is gone (reset).
  Stream<SessionInfo?> watchSession(String uid, String sessionId) =>
      _sessions(uid)
          .doc(sessionId)
          .snapshots()
          .map(
            (d) =>
                d.exists ? SessionInfo.fromJson(d.id, _plain(d.data()!)) : null,
          );

  /// Sets of one session, in the order they were done.
  Stream<List<LoggedSet>> watchSessionSets(String uid, String sessionId) =>
      _sets(uid)
          .where('sessionId', isEqualTo: sessionId)
          .snapshots()
          .map(
            (q) =>
                [for (final d in q.docs) LoggedSet.fromJson(_plain(d.data()))]
                  ..sort(_byTime),
          );

  /// Every set of one exercise, oldest first.
  Stream<List<LoggedSet>> watchExerciseSets(String uid, String exerciseCode) =>
      _sets(uid)
          .where('exerciseCode', isEqualTo: exerciseCode)
          .snapshots()
          .map(
            (q) =>
                [
                  for (final d in q.docs) LoggedSet.fromJson(_plain(d.data())),
                ]..sort((a, b) {
                  final date = a.date.compareTo(b.date);
                  return date != 0 ? date : a.setNumber.compareTo(b.setNumber);
                }),
          );

  /// Cardio of one session.
  Stream<List<CardioEntry>> watchSessionCardio(String uid, String sessionId) =>
      _cardio(uid)
          .where('sessionId', isEqualTo: sessionId)
          .snapshots()
          .map((q) => [for (final d in q.docs) CardioEntry.fromJson(d.data())]);

  /// Every cardio entry on or after [date] (`YYYY-MM-DD`).
  Stream<List<CardioEntry>> watchCardioSince(String uid, String date) =>
      _cardio(uid)
          .where('date', isGreaterThanOrEqualTo: date)
          .snapshots()
          .map((q) => [for (final d in q.docs) CardioEntry.fromJson(d.data())]);

  static int _byTime(LoggedSet a, LoggedSet b) {
    final at = a.performedAt, bt = b.performedAt;
    if (at != null && bt != null && at != bt) return at.compareTo(bt);
    final code = a.exerciseCode.compareTo(b.exerciseCode);
    return code != 0 ? code : a.setNumber.compareTo(b.setNumber);
  }

  /// Treadmill / cardio codes logged in [sessionId].
  Stream<Set<String>> watchCardioCodes(String uid, String sessionId) =>
      _user(uid)
          .collection('cardio')
          .where('sessionId', isEqualTo: sessionId)
          .snapshots()
          .map(
            (q) => {for (final d in q.docs) d.data()['exerciseCode'] as String},
          );

  /// Sets of the most recent earlier session of [exerciseCode], for auto-fill
  /// and the progression suggestion. Reads the cache first, so it also
  /// answers offline.
  Future<List<LoggedSet>> lastSessionSets(
    String uid,
    String exerciseCode, {
    required String excludeSessionId,
  }) async {
    final query = _sets(uid)
        .where('exerciseCode', isEqualTo: exerciseCode)
        .orderBy('performedAt', descending: true)
        .limit(20);
    final QuerySnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await query.snapshots().first;
    } on FirebaseException {
      return const [];
    }
    final sets = [
      for (final d in snapshot.docs) LoggedSet.fromJson(_plain(d.data())),
    ].where((s) => s.sessionId != excludeSessionId).toList();
    if (sets.isEmpty) return const [];
    final latest = sets.first.sessionId;
    return sets.where((s) => s.sessionId == latest).toList()
      ..sort((a, b) => a.setNumber.compareTo(b.setNumber));
  }

  /// [dayId] is the program day the user picked (Full Body / Push / Pull),
  /// not the weekday (owner, 2026-12-24).
  void startSession(
    String uid, {
    required String sessionId,
    required String date,
    required String dayId,
    required String title,
    required String? dayType,
    required DateTime now,
  }) {
    unawaited(
      _sessions(uid).doc(sessionId).set({
        'date': date,
        'dayId': dayId,
        'title': title,
        'dayType': dayType,
        'startedAt': Timestamp.fromDate(now),
        'finishedAt': null,
        'restSeconds': 0,
        'overRestSeconds': 0,
        'skipped': <String>[],
        'swaps': <String, String>{},
        'extras': <String, Object?>{},
        'note': null,
      }),
    );
  }

  /// Another day type, before anything was logged.
  void changeDay(
    String uid, {
    required String sessionId,
    required String dayId,
    required String title,
    required String? dayType,
  }) {
    unawaited(
      _sessions(uid).doc(sessionId).update({
        'dayId': dayId,
        'title': title,
        'dayType': dayType,
        'skipped': <String>[],
        'swaps': <String, String>{},
        'currentEquipment': null,
      }),
    );
  }

  /// The machine the user is on now.
  void setCurrentEquipment(String uid, String sessionId, String equipmentId) {
    unawaited(
      _sessions(uid).doc(sessionId).update({'currentEquipment': equipmentId}),
    );
  }

  /// Marks exercises as skipped, or takes them off the skipped list.
  void setSkipped(
    String uid,
    String sessionId,
    Iterable<String> codes, {
    required bool skipped,
  }) {
    final list = codes.toList();
    if (list.isEmpty) return;
    unawaited(
      _sessions(uid).doc(sessionId).update({
        'skipped': skipped
            ? FieldValue.arrayUnion(list)
            : FieldValue.arrayRemove(list),
      }),
    );
  }

  /// Do [to] instead of the program's [from] in this session; `null` undoes
  /// the swap.
  void setSwap(String uid, String sessionId, String from, String? to) {
    unawaited(
      _sessions(uid)
          .doc(sessionId)
          .update({'swaps.$from': to ?? FieldValue.delete()}),
    );
  }

  /// Adds an exercise to this session only ("Tambah latihan", owner
  /// 2026-12-24). [now] keeps the order in which exercises were added.
  void addExtra(
    String uid,
    String sessionId,
    ProgramExercise target,
    DateTime now,
  ) {
    unawaited(
      _sessions(uid).doc(sessionId).update({
        'extras.${target.exerciseCode}': {
          ...target.toJson()..remove('exerciseCode'),
          'addedAt': now.millisecondsSinceEpoch,
        },
      }),
    );
  }

  /// Takes an added exercise out of the session again.
  void removeExtra(String uid, String sessionId, String code) {
    unawaited(
      _sessions(uid)
          .doc(sessionId)
          .update({'extras.$code': FieldValue.delete()}),
    );
  }

  /// Deletes the sets of one exercise in a session (undo / "batalkan").
  void deleteExercise(
    String uid, {
    required String sessionId,
    required String exerciseCode,
    required Iterable<int> setNumbers,
  }) {
    final batch = _db.batch();
    for (final n in setNumbers) {
      batch.delete(_sets(uid).doc('${sessionId}_${exerciseCode}_$n'));
    }
    unawaited(batch.commit());
  }

  /// Writes all sets of one exercise in one batch. Set IDs are derived from
  /// the session, exercise and set number, so logging an exercise again
  /// overwrites it instead of duplicating it.
  void logExercise(
    String uid, {
    required String sessionId,
    required String date,
    required String exerciseCode,
    required List<SetEntry> sets,
    required DateTime now,
  }) {
    final batch = _db.batch();
    for (final (i, entry) in sets.indexed) {
      final number = i + 1;
      batch.set(_sets(uid).doc('${sessionId}_${exerciseCode}_$number'), {
        'sessionId': sessionId,
        'date': date,
        // Client time keeps the order correct while offline.
        'performedAt': Timestamp.fromDate(now.add(Duration(seconds: i))),
        'exerciseCode': exerciseCode,
        'setNumber': number,
        'weightKg': entry.weightKg,
        'reps': entry.reps,
        'rir': entry.rir,
      });
    }
    unawaited(batch.commit());
  }

  void logCardio(
    String uid, {
    required String sessionId,
    required String date,
    required String exerciseCode,
    required int minutes,
    double? incline,
    double? speedKmh,
  }) {
    unawaited(
      _user(uid).collection('cardio').doc('${sessionId}_$exerciseCode').set({
        'sessionId': sessionId,
        'date': date,
        'exerciseCode': exerciseCode,
        'minutes': minutes,
        'incline': incline,
        'speedKmh': speedKmh,
        'distanceKm': null,
      }),
    );
  }

  /// Deletes a whole session: the session document, its [sets] and its
  /// cardio entries ([cardioCodes]), so the day starts over (owner,
  /// 2026-12-24: "reset training"). IDs are known, so it works offline.
  void resetSession(
    String uid, {
    required String sessionId,
    required Iterable<LoggedSet> sets,
    required Iterable<String> cardioCodes,
  }) {
    final batch = _db.batch()..delete(_sessions(uid).doc(sessionId));
    for (final s in sets) {
      batch.delete(
        _sets(uid).doc('${s.sessionId}_${s.exerciseCode}_${s.setNumber}'),
      );
    }
    for (final code in cardioCodes) {
      batch.delete(_user(uid).collection('cardio').doc('${sessionId}_$code'));
    }
    unawaited(batch.commit());
  }

  void finishSession(String uid, String sessionId, DateTime now) {
    unawaited(
      _sessions(uid)
          .doc(sessionId)
          .update({'finishedAt': Timestamp.fromDate(now)}),
    );
  }

  /// Stops the workout time until [resumeSession].
  void pauseSession(String uid, String sessionId, DateTime now) {
    unawaited(
      _sessions(uid)
          .doc(sessionId)
          .update({'pausedAt': Timestamp.fromDate(now)}),
    );
  }

  /// [pausedSeconds] is the length of all pauses together.
  void resumeSession(
    String uid,
    String sessionId, {
    required int pausedSeconds,
  }) {
    unawaited(
      _sessions(uid)
          .doc(sessionId)
          .update({'pausedAt': null, 'pausedSeconds': pausedSeconds}),
    );
  }

  /// Keeps the running rest, in case the phone closes the app.
  void saveRunningRest(String uid, String sessionId, RunningRest rest) {
    unawaited(_sessions(uid).doc(sessionId).update({'rest': rest.toJson()}));
  }

  /// The rest is over: adds what was used of it to the session.
  void addRest(
    String uid,
    String sessionId, {
    required int restSeconds,
    required int overRestSeconds,
  }) {
    unawaited(
      _sessions(uid).doc(sessionId).update({
        'rest': null,
        'restSeconds': FieldValue.increment(restSeconds),
        'overRestSeconds': FieldValue.increment(overRestSeconds),
      }),
    );
  }

  /// Marks a day as rest day (owner, 2026-12-29). It takes the place of the
  /// day's session, which has nothing logged yet; [resetSession] unlocks the
  /// day again. Never finished and without sets, so it counts nowhere as a
  /// workout.
  void markRestDay(String uid, String date) {
    unawaited(
      _sessions(uid).doc(date).set({
        'date': date,
        'dayId': SessionInfo.restDay,
        'title': 'Rest Day',
        'dayType': SessionInfo.restDay,
        'startedAt': null,
        'finishedAt': null,
      }),
    );
  }

  /// Firestore [Timestamp]s become [DateTime]s, so the domain models stay
  /// free of Firestore types.
  static Map<String, dynamic> _plain(Map<String, dynamic> data) => {
    for (final e in data.entries)
      e.key: e.value is Timestamp ? (e.value as Timestamp).toDate() : e.value,
  };
}
