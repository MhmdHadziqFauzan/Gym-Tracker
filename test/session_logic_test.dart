import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/domain/format.dart';
import 'package:gymtracker/domain/program.dart';
import 'package:gymtracker/domain/session.dart';
import 'package:gymtracker/features/session/session_logic.dart';
import 'package:gymtracker/src/rust/api/model.dart' as core;

void main() {
  const target = ProgramExercise(
    exerciseCode: '031',
    sets: 3,
    repsMin: 10,
    repsMax: 12,
    restSeconds: 120,
  );
  LoggedSet set(int n, double w, int r) => LoggedSet(
    sessionId: '2026-12-16',
    date: '2026-12-16',
    exerciseCode: '031',
    setNumber: n,
    weightKg: w,
    reps: r,
  );

  group('prefill', () {
    test('never logged: no weight, bottom of the rep range', () {
      final p = prefill(
        target: target,
        last: const [],
        suggestion: const core.Suggestion.noData(),
      );
      expect(p.weightKg, isNull);
      expect(p.reps, [10, 10, 10]);
    });

    test('hold keeps the weight and last reps to beat', () {
      final p = prefill(
        target: target,
        last: [set(1, 40, 12), set(2, 40, 11), set(3, 40, 9)],
        suggestion: const core.Suggestion.hold(weightKg: 40, reason: ''),
      );
      expect(p.weightKg, 40);
      expect(p.reps, [12, 11, 9]);
    });

    test('increase starts the new weight at the bottom of the range', () {
      final p = prefill(
        target: target,
        last: [set(1, 40, 12), set(2, 40, 12), set(3, 40, 12)],
        suggestion: const core.Suggestion.increase(
          fromKg: 40,
          toKg: 45,
          reason: '',
        ),
      );
      expect(p.weightKg, 45);
      expect(p.reps, [10, 10, 10]);
    });

    test('deload uses its own set count', () {
      final p = prefill(
        target: target,
        last: [set(1, 40, 12)],
        suggestion: const core.Suggestion.deload(toKg: 30, sets: 2, reason: ''),
      );
      expect(p.weightKg, 30);
      expect(p.reps, [12, 12]);
    });
  });

  group('weight steps', () {
    final machine = core.LoadConfig(
      loadType: core.LoadType.selectorized,
      incrementKg: 5,
      dumbbellWeightsKg: Float64List(0),
    );
    final dumbbell = core.LoadConfig(
      loadType: core.LoadType.dumbbell,
      incrementKg: 0,
      dumbbellWeightsKg: Float64List.fromList([4, 2, 6, 12.5, 10]),
    );

    test('machine steps down by the increment, not below 0', () {
      expect(previousWeight(40, machine), 35);
      expect(previousWeight(3, machine), 0);
      expect(startWeight(machine), 5);
    });

    test('dumbbells step to the next lighter pair', () {
      expect(previousWeight(12.5, dumbbell), 10);
      expect(previousWeight(2, dumbbell), 2);
      expect(startWeight(dumbbell), 2);
    });
  });

  group('format', () {
    test('English numbers', () {
      expect(formatNumber(42.5), '42.5');
      expect(formatNumber(40), '40');
      expect(formatNumber(4250), '4,250');
      expect(formatNumber(1234567.25), '1,234,567.25');
      expect(formatKg(12.5), '12.5 kg');
      expect(parseNumber('42,5'), 42.5);
      expect(parseNumber('42.5'), 42.5);
      expect(parseNumber('x'), isNull);
    });

    test('dates', () {
      expect(formatIsoDate(DateTime(2026, 1, 5)), '2026-01-05');
      expect(parseIsoDate('2026-12-25'), DateTime(2026, 12, 25));
      expect(mondayOf(DateTime(2026, 12, 27, 18)), DateTime(2026, 12, 21));
      expect(formatDayMonth(DateTime(2026, 12, 23)), 'December 23');
      expect(weekdayShort(1), 'Mon');
      expect(formatShortDate(DateTime(2026, 12, 24)), 'Thu, Dec 24');
      expect(
        formatLongDate(DateTime(2026, 12, 24)),
        'Thursday, December 24, 2026',
      );
      expect(formatTime(DateTime(2026, 12, 24, 8, 5)), '08:05');
      expect(plural(1, 'set'), '1 set');
      expect(plural(3, 'set'), '3 sets');
    });
  });

  test('session report sums sets per session', () {
    final reports = SessionReport.build(
      const [
        SessionInfo(id: 'b', date: '2026-12-18', dayId: 'fri', title: 'Pull B'),
        SessionInfo(id: 'a', date: '2026-12-16', dayId: 'wed', title: 'Pull A'),
      ],
      [
            set(1, 40, 10),
            set(2, 40, 10),
            const LoggedSet(
              sessionId: 'b',
              date: '2026-12-18',
              exerciseCode: '003',
              setNumber: 1,
              weightKg: 50,
              reps: 10,
            ),
          ]
          .map((s) => s.sessionId == '2026-12-16' ? _withSession(s, 'a') : s)
          .toList(),
    );
    expect(reports.map((r) => r.setCount), [1, 2]);
    expect(reports.last.volumeKg, 800);
    expect(reports.first.exerciseCount, 1);
  });
}

LoggedSet _withSession(LoggedSet s, String id) => LoggedSet(
  sessionId: id,
  date: s.date,
  exerciseCode: s.exerciseCode,
  setNumber: s.setNumber,
  weightKg: s.weightKg,
  reps: s.reps,
);
