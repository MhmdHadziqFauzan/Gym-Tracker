/// Backup mapping, reminder dates and the motion files.
library;

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/widgets/exercise_motion.dart';
import 'package:gymtracker/data/backup_repository.dart';
import 'package:gymtracker/data/rest_alerts.dart';

void main() {
  group('backup', () {
    test('a set survives export and import', () {
      final at = DateTime.utc(2026, 12, 21, 11, 30);
      final stored = {
        'date': '2026-12-21',
        'weightKg': 42.5,
        'rir': null,
        'performedAt': Timestamp.fromDate(at),
      };
      final text = jsonEncode({...BackupRepository.encode(stored), 'id': 's1'});
      final (id, data) = BackupRepository.documentOf(
        jsonDecode(text) as Map<String, dynamic>,
        'id',
      )!;
      expect(id, 's1');
      expect(data, stored);
    });

    test('the date stays a field where it is the ID', () {
      final (id, data) = BackupRepository.documentOf({
        'date': '2026-12-19',
        'weightKg': 78,
      }, 'date')!;
      expect(id, '2026-12-19');
      expect(data['date'], '2026-12-19');
    });

    test('unusable IDs are left out', () {
      for (final id in ['', 'a/b', 3, null]) {
        expect(BackupRepository.documentOf({'id': id}, 'id'), isNull);
      }
    });
  });

  test('the reminder is always in the future, on its weekday', () {
    final thursday = DateTime(2026, 12, 24, 17);
    expect(
      LocalRestAlerts.nextOn(thursday, 4, 18, 0),
      DateTime(2026, 12, 24, 18),
    );
    expect(
      LocalRestAlerts.nextOn(thursday, 4, 17, 0),
      DateTime(2026, 12, 31, 17),
    );
    expect(
      LocalRestAlerts.nextOn(thursday, 1, 6, 30),
      DateTime(2026, 12, 28, 6, 30),
    );
  });

  test('every exercise has a motion file that parses', () {
    final codes = [
      for (final e in jsonDecode(
        File('assets/seed/exercises.json').readAsStringSync(),
      ) as List)
        (e as Map)['code'] as String,
    ];
    expect(codes, hasLength(71));
    for (final code in codes) {
      final text = File('assets/motion/$code.json').readAsStringSync();
      expect(() => MotionClip.parse(text), returnsNormally, reason: code);
    }
  });
}
