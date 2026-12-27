/// Calls the real Rust `gym_core` library from Dart, on the host machine.
///
/// Needs the host build of the crate first:
///   cd rust && cargo build
/// (CI does this before `flutter test`.)
@TestOn('vm')
library;

import 'dart:convert';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/src/rust/api/backup.dart';
import 'package:gymtracker/src/rust/api/model.dart';
import 'package:gymtracker/src/rust/api/progression.dart';
import 'package:gymtracker/src/rust/api/stats.dart';

import 'support/rust_host.dart';

void main() {
  setUpAll(initRustHost);

  final machine = LoadConfig(
    loadType: LoadType.selectorized,
    incrementKg: 5,
    dumbbellWeightsKg: Float64List(0),
  );
  const target = Target(sets: 3, repsMin: 10, repsMax: 12);
  SetResult set(double weight, int reps) =>
      SetResult(weightKg: weight, reps: reps);

  group('progression', () {
    test('increase when every set reaches the top of the range', () {
      final suggestion = suggestNext(
        target: target,
        lastSession: [set(40, 12), set(40, 12), set(40, 13)],
        load: machine,
        weekInCycle: 2,
      );
      // Sealed class: the switch must cover every case.
      final text = switch (suggestion) {
        Suggestion_Increase(:final fromKg, :final toKg) => '$fromKg -> $toKg',
        Suggestion_Hold() => 'hold',
        Suggestion_Deload() => 'deload',
        Suggestion_NoData() => 'no data',
      };
      expect(text, '40.0 -> 45.0');
    });

    test('deload in week 6 and no data without history', () {
      final deload = suggestNext(
        target: target,
        lastSession: [set(50, 12), set(50, 12), set(50, 12)],
        load: machine,
        weekInCycle: 6,
      );
      expect(deload, isA<Suggestion_Deload>());
      expect((deload as Suggestion_Deload).toKg, 40);
      expect(deload.sets, 2);
      expect(deload.reason, contains('40 kg'));

      final none = suggestNext(
        target: target,
        lastSession: const [],
        load: machine,
        weekInCycle: 1,
      );
      expect(none, isA<Suggestion_NoData>());
    });

    test('dumbbell steps and cycle weeks', () {
      final rack = LoadConfig(
        loadType: LoadType.dumbbell,
        incrementKg: 0,
        dumbbellWeightsKg: Float64List.fromList([10, 12.5, 15]),
      );
      expect(nextWeight(currentKg: 10, load: rack), 12.5);
      expect(weekInCycle(cycleStart: '2026-12-21', today: '2027-01-25'), 6);
      expect(defaultRestSeconds(kind: ExerciseKind.compound), 120);
    });

    test('a bad date throws DateError', () {
      expect(
        () => weekInCycle(cycleStart: '2026-02-30', today: '2026-12-23'),
        throwsA(isA<DateError>()),
      );
    });
  });

  group('stats', () {
    test('e1RM and per-date stats', () async {
      expect(estimate1Rm(weightKg: 60, reps: 5), closeTo(70, 1e-9));
      final stats = await exerciseStats(
        sets: [
          SetRecord(
            sessionId: 's1',
            date: '2026-12-23',
            exerciseCode: '031',
            setNumber: 1,
            weightKg: 40,
            reps: 12,
          ),
        ],
      );
      expect(stats.points.single.date, '2026-12-23');
      expect(stats.bestE1RmKg, closeTo(56, 1e-9));
    });
  });

  test('weight trend crosses the bridge', () {
    final trend = weightTrend(
      entries: const [
        WeightEntry(date: '2026-12-24', weightKg: 73),
        WeightEntry(date: '2026-12-17', weightKg: 74),
      ],
    );
    expect(trend.latest?.date, '2026-12-24');
    expect(trend.change7DKg, closeTo(-1, 1e-9));
    expect(trend.points.map((p) => p.date), ['2026-12-17', '2026-12-24']);
    expect(
      () => weightTrend(entries: const [WeightEntry(date: 'x', weightKg: 1)]),
      throwsA(isA<DateError>()),
    );
  });

  group('backup', () {
    Map<String, Object?> backup() => {
      'format': 'gym-tracker-backup',
      'schemaVersion': 1,
      'exportedAt': '2026-12-23T10:00:00Z',
      'settings': <String, Object?>{},
      'programDays': [
        {'dayId': 'wed'},
      ],
      'sessions': [
        {'id': 's1', 'date': '2026-12-23'},
      ],
      'sets': [
        {
          'id': 'a',
          'sessionId': 's1',
          'date': '2026-12-23',
          'exerciseCode': '031',
          'setNumber': 1,
          'weightKg': 40,
          'reps': 12,
        },
      ],
      'cardio': <Object?>[],
      'bodyWeight': <Object?>[],
    };

    test('valid backup gives a summary', () async {
      final summary = await validateBackup(json: jsonEncode(backup()));
      expect(summary.setCount, 1);
      expect(summary.sessionCount, 1);
    });

    test('broken backup throws BackupError with the field path', () async {
      final broken = backup();
      (broken['sets']! as List).first['reps'] = -1;
      await expectLater(
        validateBackup(json: jsonEncode(broken)),
        throwsA(
          isA<BackupError_InvalidField>().having(
            (e) => e.path,
            'path',
            'sets[0].reps',
          ),
        ),
      );
    });
  });
}
