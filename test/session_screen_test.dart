/// Session flow with the real Rust core and a fake repository (no Firebase).
@TestOn('vm')
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gymtracker/app/providers.dart';
import 'package:gymtracker/app/theme.dart';
import 'package:gymtracker/app/widgets/swipe_to_confirm.dart';
import 'package:gymtracker/data/seed_repository.dart';
import 'package:gymtracker/data/user_repository.dart';
import 'package:gymtracker/domain/catalog.dart';
import 'package:gymtracker/domain/program.dart';
import 'package:gymtracker/domain/session.dart';
import 'package:gymtracker/features/session/session_screen.dart';
import 'package:gymtracker/features/today/today_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/rust_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  late ProgramSeed program;
  // Friday: Pull B (003 lat pulldown, 007 + 017 + 018 cable station, 035).
  final friday = DateTime(2026, 12, 25, 18);

  setUpAll(() async {
    await initRustHost();
    final seed = SeedRepository(rootBundle);
    catalog = await seed.loadCatalog();
    program = await seed.loadProgram();
  });

  ProgramDay day(String id) => program.days.firstWhere((d) => d.dayId == id);

  Future<FakeSessionRepository> pump(
    WidgetTester tester,
    Widget screen, {
    String dayId = 'fri',
    Map<String, List<LoggedSet>> history = const {},
    List<SessionInfo> sessions = const [],
    List<LoggedSet> sets = const [],
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final repo = FakeSessionRepository(history: history);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith((ref) async => catalog),
          authStateProvider.overrideWith((ref) => Stream.value(null)),
          uidProvider.overrideWithValue('u1'),
          clockProvider.overrideWithValue(() => friday),
          todayProgramProvider.overrideWith(
            (ref) => Stream.value(
              ProgramDaySnapshot(day: day(dayId), hasPendingWrites: false),
            ),
          ),
          userSettingsProvider.overrideWith(
            (ref) =>
                Stream.value(UserSettings.fromJson(program.defaultSettings)),
          ),
          recentSessionsProvider.overrideWith((ref) => Stream.value(sessions)),
          recentSetsProvider.overrideWith((ref) => Stream.value(sets)),
          sessionRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp.router(
          theme: buildDarkTheme(),
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (context, state) => screen),
              GoRoute(
                path: '/session',
                builder: (context, state) => const Text('SESSION'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('picker opens with compounds and locks isolation work', (
    tester,
  ) async {
    await pump(tester, const SessionScreen());
    expect(find.text('Pull B'), findsOneWidget);
    expect(
      find.text('Mulai dengan 2 gerakan compound selagi tenaga penuh'),
      findsOneWidget,
    );
    expect(find.text('MULAI DI SINI'), findsOneWidget);
    // Rear delt fly (E07) is isolation only: locked for now.
    expect(find.text('NANTI'), findsOneWidget);

    await tester.tap(find.text('Rear Delt / Pec Fly Machine'));
    await tester.pump();
    expect(
      find.text('Mulai dengan 2 gerakan compound selagi tenaga penuh'),
      findsNWidgets(2),
    );
  });

  testWidgets('equipment intro, suggestion and swipe logs the sets', (
    tester,
  ) async {
    final repo = await pump(
      tester,
      const SessionScreen(),
      history: {
        '003': [
          for (var n = 1; n <= 3; n++)
            LoggedSet(
              sessionId: '2026-12-18',
              date: '2026-12-18',
              exerciseCode: '003',
              setNumber: n,
              weightKg: 40,
              reps: 10,
            ),
        ],
      },
    );

    await tester.tap(find.text('Lat Pulldown'));
    await tester.pumpAndSettle();

    expect(find.text('Close-Grip Lat Pulldown'), findsOneWidget);
    expect(find.text('3 set × 10 reps'), findsOneWidget);
    // Every set hit 10 (the top of 3 x 10): Rust suggests the next plate.
    expect(find.text('Naik ke 45 kg'), findsOneWidget);
    expect(find.text('45'), findsOneWidget);
    expect(
      find.text('Terakhir 18 Desember: 40 kg × 10, 10, 10'),
      findsOneWidget,
    );

    await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
    await tester.pumpAndSettle();

    expect(repo.logged['003']!.map((s) => s.weightKg), [45, 45, 45]);
    expect(repo.logged['003']!.map((s) => s.reps), [10, 10, 10]);
    // Back on the picker, one compound left.
    expect(
      find.text('1 gerakan compound lagi sebelum isolasi'),
      findsOneWidget,
    );
  });

  testWidgets('one equipment with several exercises offers a choice', (
    tester,
  ) async {
    await pump(tester, const SessionScreen());
    await tester.tap(find.text('Cable Station'));
    await tester.pumpAndSettle();

    expect(find.text('Pilih gerakan'), findsOneWidget);
    expect(find.text('3 gerakan hari ini · 3 tersisa'), findsOneWidget);
    // The compound row is chosen; the curls wait for the opening.
    expect(find.text('One-Arm Cable Row'), findsNWidgets(2));
    expect(find.text('3 set × 10 reps per sisi'), findsOneWidget);
    expect(find.text('Gerakan baru: mulai ringan'), findsOneWidget);

    await tester.tap(find.text('Cable Curl (Straight Bar)'));
    await tester.pump();
    expect(find.text('One-Arm Cable Row'), findsNWidgets(2));
  });

  testWidgets('cardio day goes straight to the treadmill', (tester) async {
    final repo = await pump(tester, const SessionScreen(), dayId: 'sat');
    expect(find.text('Geser untuk simpan treadmill'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);

    await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(repo.cardio['061'], 30);
    expect(repo.finished, ['2026-12-25']);
    expect(find.text('Latihan selesai!'), findsOneWidget);
  });

  testWidgets('home shows today and the last sessions', (tester) async {
    final repo = await pump(
      tester,
      const TodayScreen(),
      sessions: const [
        SessionInfo(
          id: '2026-12-23',
          date: '2026-12-23',
          dayId: 'wed',
          title: 'Pull A',
        ),
      ],
      sets: const [
        LoggedSet(
          sessionId: '2026-12-23',
          date: '2026-12-23',
          exerciseCode: '031',
          setNumber: 1,
          weightKg: 50,
          reps: 12,
        ),
      ],
    );
    expect(find.text('Pull B'), findsOneWidget);
    expect(find.text('5 gerakan · 14 set · treadmill 30 mnt'), findsOneWidget);
    expect(find.text('Mulai latihan'), findsOneWidget);
    expect(find.text('Pull A'), findsOneWidget);
    expect(find.text('600'), findsWidgets);

    await tester.tap(find.text('Mulai latihan'));
    await tester.pumpAndSettle();
    expect(repo.started, ['2026-12-25']);
    expect(find.text('SESSION'), findsOneWidget);
  });
}
