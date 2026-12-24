import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/data/seed_repository.dart';
import 'package:gymtracker/data/user_repository.dart';
import 'package:gymtracker/domain/catalog.dart';
import 'package:gymtracker/domain/program.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = SeedRepository(rootBundle);

  group('catalog (spec 4)', () {
    late Catalog catalog;
    setUpAll(() async => catalog = await repo.loadCatalog());

    test('has 16 equipment and 70 exercises with fixed codes', () {
      expect(catalog.equipment, hasLength(16));
      expect(catalog.exercises, hasLength(70));
      expect(catalog.exercises.first.code, '001');
      expect(catalog.exercises.last.code, '070');
      // Seated Leg Curl, added 2026-12-24 (owner).
      expect(catalog.exerciseByCode('070')!.equipmentId, 'E16');
      expect(catalog.exerciseByCode('070')!.kind, ExerciseKind.isolation);
      expect(
        catalog.loadTypeOf(catalog.exerciseByCode('070')!),
        LoadType.selectorized,
      );
    });

    test('every exercise points to known equipment and has art', () async {
      for (final e in catalog.exercises) {
        expect(catalog.equipmentById(e.equipmentId), isNotNull, reason: e.code);
        await rootBundle.load(e.illustrationAsset);
      }
      for (final e in catalog.equipment) {
        await rootBundle.load(e.artAsset);
      }
    });

    test('load type override and kinds', () {
      final dumbbellPreacher = catalog.exerciseByCode('040')!;
      expect(catalog.loadTypeOf(dumbbellPreacher), LoadType.dumbbell);
      expect(
        catalog.loadTypeOf(catalog.exerciseByCode('037')!),
        LoadType.plateLoaded,
      );
      expect(catalog.exerciseByCode('021')!.kind, ExerciseKind.core);
      expect(catalog.exerciseByCode('064')!.kind, ExerciseKind.compound);
      expect(catalog.exerciseByCode('061')!.kind, ExerciseKind.cardio);
      expect(catalog.exerciseByCode('011')!.kind, ExerciseKind.isolation);
    });

    test('search by code prefix, name and equipment name', () {
      expect(catalog.search('022').map((e) => e.code), ['022']);
      expect(catalog.search('02').length, 10); // 020-029
      expect(catalog.search('face pull').map((e) => e.code), contains('009'));
      expect(catalog.search('treadmill').map((e) => e.code), [
        '061',
        '062',
        '063',
      ]);
      expect(catalog.search('   '), isEmpty);
    });
  });

  group('default program (spec 3)', () {
    late ProgramSeed seed;
    setUpAll(() async => seed = await repo.loadProgram());

    test('has every weekday in order', () {
      expect(seed.days.map((d) => d.dayId), [
        'mon',
        'tue',
        'wed',
        'thu',
        'fri',
        'sat',
        'sun',
      ]);
      expect(seed.days.map((d) => d.weekday), [1, 2, 3, 4, 5, 6, 7]);
    });

    test('Monday is Full Body starting with leg press', () {
      final mon = seed.days.first;
      expect(mon.title, 'Full Body');
      expect(mon.exercises.first.exerciseCode, '064');
      expect(mon.exercises.first.targetLabel, '3 x 12');
      expect(mon.exercises.first.restSeconds, 120); // upper bound of 90-120
      expect(mon.treadmill!.exerciseCode, '062');
      expect(mon.treadmill!.minutes, 20);
      // Whole body; the leg curl only on this leg-focused day (owner).
      expect(mon.exercises.map((e) => e.exerciseCode), [
        '064', '022', '001', '011', '021', '070', //
      ]);
      for (final day in seed.days.skip(1)) {
        expect(
          day.exercises.map((e) => e.exerciseCode),
          isNot(contains('070')),
        );
      }
    });

    test('rep ranges and notes', () {
      final fri = seed.days.firstWhere((d) => d.dayId == 'fri');
      final oneArmRow = fri.exercises.firstWhere(
        (e) => e.exerciseCode == '007',
      );
      expect(oneArmRow.targetLabel, '3 x 10 per sisi');
      final wed = seed.days.firstWhere((d) => d.dayId == 'wed');
      expect(wed.exercises.first.targetLabel, '3 x 10-12');
    });

    test('Sunday is a rest day', () {
      expect(seed.days.last.isRestDay, isTrue);
      expect(seed.days[5].isRestDay, isFalse); // Saturday: optional walk
    });

    test('Firestore body round-trips', () {
      for (final day in seed.days) {
        final back = ProgramDay.fromJson({
          ...day.toFirestore(),
          'dayId': day.dayId,
        });
        expect(back.toFirestore(), day.toFirestore());
      }
    });
  });

  group('seed migration', () {
    late ProgramSeed seed;
    setUpAll(() async => seed = await repo.loadProgram());

    const v1Dumbbells = [2, 4, 6, 8, 10, 12.5, 15, 17.5, 20, 22.5, 25];

    test('v2 dumbbell rack is 2,5-30 kg (owner, 2026-12-23)', () {
      expect(seed.seedVersion, 3);
      expect(seed.defaultSettings['dumbbellWeightsKg'], [
        2.5, 5, 7.5, 10, 12.5, 15, 17.5, 20, 25, 30, //
      ]);
    });

    test('v1 user with the default rack gets the new rack', () {
      final changes = UserRepository.seedMigration(
        {
          'seedVersion': 1,
          'settings': {'dumbbellWeightsKg': v1Dumbbells},
        },
        1,
        seed,
      );
      expect(changes['seedVersion'], 3);
      expect(
        changes['settings.dumbbellWeightsKg'],
        seed.defaultSettings['dumbbellWeightsKg'],
      );
    });

    test('a rack the user edited is kept', () {
      final changes = UserRepository.seedMigration(
        {
          'settings': {
            'dumbbellWeightsKg': [5, 10, 15],
          },
        },
        1,
        seed,
      );
      expect(changes, {'seedVersion': 3});
    });

    test('an up-to-date user needs nothing', () {
      expect(UserRepository.seedMigration({}, 3, seed), isEmpty);
      expect(UserRepository.programAdditions(3, seed), isEmpty);
    });

    test('v3 appends the leg curl to Full Body only', () {
      final added = UserRepository.programAdditions(2, seed);
      expect(added.keys, ['mon']);
      expect(added['mon']!.single['exerciseCode'], '070');
      expect(added['mon']!.single['sets'], 2);
      expect(UserRepository.seedMigration({}, 2, seed), {'seedVersion': 3});
    });
  });
}
