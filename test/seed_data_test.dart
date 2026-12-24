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

    test('has 15 equipment and 69 exercises with fixed codes', () {
      expect(catalog.equipment, hasLength(15));
      expect(catalog.exercises, hasLength(69));
      expect(catalog.exercises.first.code, '001');
      expect(catalog.exercises.last.code, '069');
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
      expect(seed.seedVersion, 2);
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
      expect(changes['seedVersion'], 2);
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
      expect(changes, {'seedVersion': 2});
    });

    test('an up-to-date user needs nothing', () {
      expect(UserRepository.seedMigration({}, 2, seed), isEmpty);
    });
  });
}
