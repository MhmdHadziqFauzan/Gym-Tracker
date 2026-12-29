import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../domain/program.dart';
import '../domain/session.dart';

/// Every program day of the user, with its sync state.
class ProgramSnapshot {
  const ProgramSnapshot({required this.days, required this.hasPendingWrites});

  /// Empty while the program has not been seeded yet.
  final List<ProgramDay> days;
  final bool hasPendingWrites;

  ProgramDay? byId(String id) => days.where((d) => d.dayId == id).firstOrNull;

  /// Days offered in the day picker, in program order (Mon..Sun).
  List<ProgramDay> ofKind(DayKind kind) =>
      days.where((d) => d.kind == kind).toList();

  /// The program day for [kind] and [variant] ("A"/"B"), falling back to
  /// the first day of that kind.
  ProgramDay? pick(DayKind kind, String variant) {
    final options = ofKind(kind);
    return options.where((d) => d.variant == variant).firstOrNull ??
        options.firstOrNull;
  }
}

/// User data under `users/{uid}` (spec 5.2).
class UserRepository {
  UserRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  /// Writes the default program and settings on first sign-in (when the user
  /// document has no `seedVersion`). The write is fire-and-forget so the UI
  /// never waits for the server (spec 2.2).
  Future<void> ensureSeeded(User user, ProgramSeed seed, DateTime today) async {
    final userDoc = _userDoc(user.uid);
    final DocumentSnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await userDoc.get();
    } on FirebaseException {
      // Offline with an empty cache: try again on the next start.
      return;
    }
    final seeded = (snapshot.data()?['seedVersion'] as num?)?.toInt();
    if (seeded != null) {
      final changes = seedMigration(snapshot.data()!, seeded, seed);
      if (changes.isEmpty) return;
      final days = userDoc.collection('program_days');
      final batch = _db.batch()..update(userDoc, changes);
      if (seeded == 5) {
        final Map<String, List<ProgramExercise>> added;
        try {
          added = {
            for (final id in seatedLatPullDays)
              if (await days.doc(id).get() case final doc when doc.exists)
                id: ?withSeatedLatPull(
                  ProgramDay.fromJson({...doc.data()!, 'dayId': id}),
                  seed,
                ),
          };
        } on FirebaseException {
          return; // Not in the cache: try again on the next start.
        }
        for (final MapEntry(key: id, value: exercises) in added.entries) {
          batch.update(days.doc(id), {
            'exercises': [for (final e in exercises) e.toJson()],
          });
        }
      }
      for (final day in programResets(seeded, seed)) {
        batch.set(days.doc(day.dayId), day.toFirestore());
      }
      unawaited(batch.commit());
      return;
    }

    final batch = _db.batch()
      ..set(userDoc, {
        // Left out when unknown so it never overwrites a name set later.
        if (user.displayName != null) 'displayName': user.displayName,
        'createdAt': FieldValue.serverTimestamp(),
        'seedVersion': seed.seedVersion,
        'settings': {
          ...seed.defaultSettings,
          'cycleStartDate': formatDate(today),
        },
      }, SetOptions(merge: true));
    for (final day in seed.days) {
      batch.set(
        userDoc.collection('program_days').doc(day.dayId),
        day.toFirestore(),
      );
    }
    unawaited(batch.commit());
  }

  /// Field updates that bring a user seeded with [from] up to [seed]. Values
  /// the user changed are kept; only untouched defaults are replaced.
  @visibleForTesting
  static Map<String, Object?> seedMigration(
    Map<String, dynamic> user,
    int from,
    ProgramSeed seed,
  ) {
    if (from >= seed.seedVersion) return const {};
    final settings = (user['settings'] as Map?) ?? const {};
    final changes = <String, Object?>{'seedVersion': seed.seedVersion};
    // v2 (2026-12-24): dumbbell rack 2,5-30 kg.
    if (from < 2) {
      final current = [
        for (final w in (settings['dumbbellWeightsKg'] as List?) ?? const [])
          (w as num).toDouble(),
      ];
      if (current.isEmpty || listEquals(current, _dumbbellsV1)) {
        changes['settings.dumbbellWeightsKg'] =
            seed.defaultSettings['dumbbellWeightsKg'];
      }
    }
    return changes;
  }

  /// Program days a newer seed rewrites whole, for a user seeded with
  /// [from]. Safe because nobody with a seed below 5 could edit the program;
  /// a later reset has to skip days with `edited: true` ([saveDay]).
  ///
  /// v5 (2026-12-24, owner: app in English): every day, for the English
  /// titles and notes. It also covers v4 (Full Body with 7 exercises and the
  /// new Leg Day) and v3 (Leg Curl, now on Leg Day).
  @visibleForTesting
  static List<ProgramDay> programResets(int from, ProgramSeed seed) => [
    if (from < 5) ...seed.days,
  ];

  /// Pull A and Pull B, which get the Seated Lat Pull in v6.
  static const seatedLatPullDays = ['wed', 'fri'];

  /// v6 (2026-12-29, owner): the exercises of [day] with the Seated Lat Pull
  /// after the last one on the same machine, so there is no walking back and
  /// forth. Everything the user changed stays; `null` when it is there already.
  @visibleForTesting
  static List<ProgramExercise>? withSeatedLatPull(
    ProgramDay day,
    ProgramSeed seed,
  ) {
    const code = '071', sameMachine = {'001', '002', '003', '004', '005'};
    final exercises = day.exercises;
    if (exercises.any((e) => e.exerciseCode == code)) return null;
    final entry = seed.days
        .firstWhere((d) => d.dayId == day.dayId)
        .exercises
        .firstWhere((e) => e.exerciseCode == code);
    final last = exercises.lastIndexWhere(
      (e) => sameMachine.contains(e.exerciseCode),
    );
    return [...exercises]
      ..insert(last < 0 ? exercises.length : last + 1, entry);
  }

  static const _dumbbellsV1 = [
    2.0, 4.0, 6.0, 8.0, 10.0, 12.5, 15.0, 17.5, 20.0, 22.5, 25.0, //
  ];

  /// Fire-and-forget (spec 2.2).
  void saveDisplayName(String uid, String displayName) {
    unawaited(
      _userDoc(uid).set({'displayName': displayName}, SetOptions(merge: true)),
    );
  }

  Stream<ProgramSnapshot> watchProgram(String uid) =>
      _userDoc(uid)
          .collection('program_days')
          .snapshots(includeMetadataChanges: true)
          .map(
            (q) => ProgramSnapshot(
              days: [
                for (final d in q.docs)
                  ProgramDay.fromJson({...d.data(), 'dayId': d.id}),
              ]..sort((a, b) => a.weekday.compareTo(b.weekday)),
              hasPendingWrites: q.metadata.hasPendingWrites,
            ),
          );

  /// Writes a day edited by the user. Fire-and-forget.
  void saveDay(String uid, ProgramDay day, {bool edited = true}) {
    unawaited(
      _userDoc(uid)
          .collection('program_days')
          .doc(day.dayId)
          .set({...day.toFirestore(), 'edited': edited}),
    );
  }

  /// Changes single settings, e.g. `{'weeklyGoal': 3}`. Fire-and-forget.
  void saveSettings(String uid, Map<String, Object?> changes) {
    unawaited(
      _userDoc(
        uid,
      ).update({for (final e in changes.entries) 'settings.${e.key}': e.value}),
    );
  }

  /// `null` = follow the program's rest per exercise. Fire-and-forget.
  void saveRestSeconds(String uid, int? seconds) {
    unawaited(_userDoc(uid).update({'settings.restSeconds': seconds}));
  }

  Stream<UserSettings> watchSettings(String uid) => _userDoc(uid)
      .snapshots()
      .map(
        (doc) => UserSettings.fromJson(
          doc.data()?['settings'] as Map<String, dynamic>?,
        ),
      );

  /// `YYYY-MM-DD` in the device time zone.
  static String formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
