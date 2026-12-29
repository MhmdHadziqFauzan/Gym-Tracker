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

    test('has 16 equipment and 71 exercises with fixed codes', () {
      expect(catalog.equipment, hasLength(16));
      expect(catalog.exercises, hasLength(71));
      expect(catalog.exercises.first.code, '001');
      expect(catalog.exercises.last.code, '071');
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

    test('has every weekday in order, then Leg Day', () {
      expect(seed.days.map((d) => d.dayId), [
        'mon',
        'tue',
        'wed',
        'thu',
        'fri',
        'sat',
        'sun',
        'leg',
      ]);
      expect(seed.days.map((d) => d.weekday), [1, 2, 3, 4, 5, 6, 7, 8]);
    });

    test('Full Body works the whole body in 7 light exercises', () {
      final mon = seed.days.first;
      expect(mon.title, 'Full Body');
      expect(mon.kind, DayKind.fullBody);
      expect(mon.exercises.first.exerciseCode, '064');
      expect(mon.exercises.first.targetLabel, '2 x 12');
      expect(mon.exercises.first.restSeconds, 120); // upper bound of 90-120
      expect(mon.treadmill!.exerciseCode, '062');
      expect(mon.treadmill!.minutes, 20);
      // Legs, chest, back, shoulders, biceps, triceps, abs (owner).
      expect(mon.exercises.map((e) => e.exerciseCode), [
        '064', '022', '001', '011', '017', '013', '021', //
      ]);
    });

    test('Leg Day is light and the only day with the leg curl', () {
      final leg = seed.days.last;
      expect(leg.dayId, 'leg');
      expect(leg.title, 'Leg Day');
      expect(leg.kind, DayKind.leg);
      expect(leg.variant, '');
      expect(leg.exercises.map((e) => e.targetLabel), [
        '3 x 12', '2 x 10', '3 x 12', '2 x 15', //
      ]);
      expect(leg.exercises.map((e) => e.exerciseCode), [
        '064', '058', '070', '068', //
      ]);
      expect(leg.treadmill!.exerciseCode, '062');
      expect(leg.treadmill!.minutes, 15);
      for (final day in seed.days.where((d) => d.dayId != 'leg')) {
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
      expect(oneArmRow.targetLabel, '3 x 10 per side');
      final wed = seed.days.firstWhere((d) => d.dayId == 'wed');
      expect(wed.exercises.first.targetLabel, '3 x 10-12');
    });

    test('Sunday is a rest day', () {
      expect(seed.days[6].isRestDay, isTrue);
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

    test('v2 dumbbell rack is 2.5-30 kg (owner, 2026-12-23)', () {
      expect(seed.seedVersion, 6);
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
      expect(changes['seedVersion'], 6);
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
      expect(changes, {'seedVersion': 6});
    });

    test('v6 adds the Seated Lat Pull to Pull A and B, edits stay', () {
      ProgramDay day(String id) => seed.days.firstWhere((d) => d.dayId == id);
      List<String>? codes(List<ProgramExercise>? list) =>
          list?.map((e) => e.exerciseCode).toList();
      List<ProgramExercise> old(String id) => [
        for (final e in day(id).exercises)
          if (e.exerciseCode != '071') e,
      ];
      expect(UserRepository.seedMigration({}, 5, seed), {'seedVersion': 6});
      expect(UserRepository.programResets(5, seed), isEmpty);
      for (final id in UserRepository.seatedLatPullDays) {
        expect(day(id).kind, DayKind.pull);
        // A default day ends up exactly like the new program.
        final added = UserRepository.withSeatedLatPull(
          day(id).copyWith(exercises: old(id)),
          seed,
        );
        expect(codes(added), codes(day(id).exercises));
        expect(UserRepository.withSeatedLatPull(day(id), seed), isNull);
      }
      // Edited: other order, no pulldown left.
      final edited = old('fri').reversed
          .where((e) => e.exerciseCode != '003')
          .toList();
      expect(
        codes(
          UserRepository.withSeatedLatPull(
            day('fri').copyWith(exercises: edited),
            seed,
          ),
        ),
        [...codes(edited)!, '071'],
      );
    });

    test('an up-to-date user needs nothing', () {
      expect(UserRepository.seedMigration({}, 6, seed), isEmpty);
      expect(UserRepository.programResets(6, seed), isEmpty);
    });

    test(
      'v5 rewrites every day (English titles, Leg Day, 7-exercise Full Body)',
      () {
        for (final from in [1, 2, 3, 4]) {
          final days = UserRepository.programResets(from, seed);
          expect(days.map((d) => d.dayId), seed.days.map((d) => d.dayId));
          expect(days.map((d) => d.dayId), containsAll(['mon', 'leg', 'sat']));
          expect(
            days.firstWhere((d) => d.dayId == 'mon').exercises,
            hasLength(7),
          );
          expect(
            days.firstWhere((d) => d.dayId == 'sat').title,
            'Cardio (optional)',
          );
        }
        expect(UserRepository.seedMigration({}, 4, seed), {'seedVersion': 6});
      },
    );
  });
}
