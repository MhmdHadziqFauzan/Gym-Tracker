/// Session flow and home with the real Rust core and a fake repository (no
/// Firebase).
@TestOn('vm')
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gymtracker/app/providers.dart';
import 'package:gymtracker/app/theme.dart';
import 'package:gymtracker/app/widgets/swipe_to_confirm.dart';
import 'package:gymtracker/data/rest_alerts.dart';
import 'package:gymtracker/data/seed_repository.dart';
import 'package:gymtracker/data/user_repository.dart';
import 'package:gymtracker/domain/catalog.dart';
import 'package:gymtracker/domain/program.dart';
import 'package:gymtracker/domain/session.dart';
import 'package:gymtracker/features/session/rest_timer.dart';
import 'package:gymtracker/features/session/session_screen.dart';
import 'package:gymtracker/features/today/today_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/rust_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  late ProgramSeed program;
  // Friday 25 Dec. Pull B: 003 lat pulldown, 007 + 017 + 018 cable station,
  // 035 rear delt fly, treadmill 061.
  final friday = DateTime(2026, 12, 25, 18);
  const today = '2026-12-25';

  setUpAll(() async {
    await initRustHost();
    final seed = SeedRepository(rootBundle);
    catalog = await seed.loadCatalog();
    program = await seed.loadProgram();
  });

  SessionInfo started(String dayId, {Set<String> skipped = const {}}) {
    final day = program.days.firstWhere((d) => d.dayId == dayId);
    return SessionInfo(
      id: today,
      date: today,
      dayId: dayId,
      title: day.title,
      dayType: day.kind?.id,
      skipped: skipped,
    );
  }

  Future<FakeSessionRepository> pump(
    WidgetTester tester,
    Widget screen, {
    Map<String, List<LoggedSet>> history = const {},
    List<SessionInfo> sessions = const [],
    List<LoggedSet> sets = const [],
    Set<String> todayCardio = const {},
    Size size = const Size(1080, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final repo = FakeSessionRepository(
      history: history,
      todayCardio: todayCardio,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith((ref) async => catalog),
          authStateProvider.overrideWith((ref) => Stream.value(null)),
          uidProvider.overrideWithValue('u1'),
          clockProvider.overrideWithValue(() => friday),
          programProvider.overrideWith(
            (ref) => Stream.value(
              ProgramSnapshot(days: program.days, hasPendingWrites: false),
            ),
          ),
          userSettingsProvider.overrideWith(
            (ref) =>
                Stream.value(UserSettings.fromJson(program.defaultSettings)),
          ),
          recentSessionsProvider.overrideWith((ref) => Stream.value(sessions)),
          recentSetsProvider.overrideWith((ref) => Stream.value(sets)),
          sessionRepositoryProvider.overrideWithValue(repo),
          restAlertsProvider.overrideWithValue(const NoRestAlerts()),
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

  /// Lets snack bars time out so no timer is left at the end of a test.
  Future<void> settleSnackBars(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  }

  final history003 = {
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
  };

  group('session', () {
    testWidgets('opens with a start slider of three cards, compounds first', (
      tester,
    ) async {
      await pump(tester, const SessionScreen(), sessions: [started('fri')]);
      expect(find.text('Pull B'), findsOneWidget);
      expect(find.text('Mulai dari alat mana?'), findsOneWidget);
      expect(
        find.text('Mulai dengan 2 gerakan compound selagi tenaga penuh'),
        findsOneWidget,
      );
      expect(find.text('MULAI DI SINI'), findsOneWidget);
      expect(find.text('Mulai di Lat Pulldown'), findsOneWidget);

      // Third card: the isolation-only machine, locked.
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('Rear Delt / Pec Fly Machine'), findsOneWidget);
      expect(find.text('NANTI'), findsOneWidget);
      expect(find.text('Kerjakan nanti'), findsOneWidget);

      await tester.tap(find.text('Lihat semua alat'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih alat'), findsOneWidget);
      expect(find.text('Ke treadmill'), findsOneWidget);
    });

    testWidgets('two weight columns, RIR, swipe, then undo', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
        history: history003,
      );
      await tester.tap(find.text('Mulai di Lat Pulldown'));
      await tester.pumpAndSettle();

      expect(find.text('Close-Grip Lat Pulldown'), findsOneWidget);
      expect(find.text('3 set × 10 reps'), findsOneWidget);
      // Every set hit 10 (the top of 3 x 10): Rust suggests the next plate.
      expect(find.text('Naik ke 45 kg'), findsOneWidget);
      expect(find.text('SET 1–2'), findsOneWidget);
      expect(find.text('SET TERAKHIR'), findsOneWidget);
      expect(find.text('45'), findsNWidgets(2));
      expect(
        find.text('Terakhir 18 Desember: 40 kg × 10, 10, 10'),
        findsOneWidget,
      );

      // Heavier last set, RIR 0 (to failure).
      await tester.tap(find.bySemanticsLabel('Tambah beban set terakhir'));
      await tester.pump();
      expect(find.text('50'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^RIR 0')));
      await tester.pump();

      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(repo.logged['003']!.map((s) => s.weightKg), [45, 45, 50]);
      expect(repo.logged['003']!.map((s) => s.rir), [null, null, 0]);
      // Back on the picker; the rest timer runs before the next equipment.
      expect(
        find.text('1 gerakan compound lagi sebelum isolasi'),
        findsOneWidget,
      );
      expect(find.text('Istirahat 2:00'), findsOneWidget);
      expect(find.text('Close-Grip Lat Pulldown tersimpan (3 set)'), findsOne);

      await tester.tap(find.text('BATALKAN'));
      await tester.pumpAndSettle();
      expect(repo.deleted, ['003']);
      expect(find.text('Istirahat 2:00'), findsNothing);
      // Back on the lat pulldown to log it again.
      expect(find.text('Geser untuk simpan'), findsOneWidget);
      await settleSnackBars(tester);
    });

    testWidgets('ticking a set off starts the rest timer', (tester) async {
      await pump(tester, const SessionScreen(), sessions: [started('fri')]);
      await tester.tap(find.text('Mulai di Lat Pulldown'));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(RegExp('^Tandai set 1 selesai')));
      await tester.pumpAndSettle();
      expect(find.text('Istirahat 2:00'), findsOneWidget);
      expect(
        find.text('Berikutnya: set 2 Close-Grip Lat Pulldown'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('^Set 1 selesai')), findsOneWidget);

      await tester.tap(find.text('+30 dtk'));
      await tester.pump();
      expect(find.text('Istirahat 2:30'), findsOneWidget);

      await tester.tap(find.byTooltip('Lewati istirahat'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Istirahat'), findsNothing);
    });

    testWidgets('skip an exercise, then bring it back', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
      );
      await tester.tap(find.text('Mulai di Lat Pulldown'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();

      expect(repo.skipped, {'003'});
      expect(find.text('DILEWATI'), findsOneWidget);
      // One compound skipped: the opening shrinks to the other one.
      expect(
        find.text('Mulai dengan 1 gerakan compound selagi tenaga penuh'),
        findsOneWidget,
      );

      await tester.tap(find.text('Lat Pulldown'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kerjakan lagi'));
      await tester.pumpAndSettle();
      expect(repo.skipped, isEmpty);
      expect(find.text('Close-Grip Lat Pulldown'), findsOneWidget);
      await settleSnackBars(tester);
    });

    testWidgets('jump to the treadmill skips what is left', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
      );
      await tester.tap(find.text('Lihat semua alat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ke treadmill'));
      await tester.pumpAndSettle();
      expect(find.text('Langsung ke treadmill?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Ke treadmill'));
      await tester.pumpAndSettle();

      expect(repo.skipped, {'003', '007', '035', '017', '018'});
      expect(find.text('Geser untuk simpan treadmill'), findsOneWidget);
    });

    testWidgets('swap to another variation on the same machine', (
      tester,
    ) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
      );
      await tester.tap(find.text('Mulai di Lat Pulldown'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ganti variasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('002 · Seated Lat Pulldown'));
      await tester.pumpAndSettle();

      expect(repo.swaps, {'003': '002'});
      expect(find.text('Seated Lat Pulldown'), findsOneWidget);
      expect(find.text('VARIASI'), findsOneWidget);
      // The program target stays.
      expect(find.text('3 set × 10 reps'), findsOneWidget);

      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(repo.logged.keys, ['002']);
      await tester.tap(find.byTooltip('Lewati istirahat'));
      await settleSnackBars(tester);
    });

    testWidgets('one equipment with several exercises offers a choice', (
      tester,
    ) async {
      await pump(tester, const SessionScreen(), sessions: [started('fri')]);
      await tester.tap(find.text('Lihat semua alat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cable Station'));
      await tester.pumpAndSettle();

      expect(find.text('Pilih gerakan'), findsOneWidget);
      expect(find.text('3 gerakan hari ini · 1 tersisa'), findsOneWidget);
      // The compound row is chosen; the curls wait for the opening.
      expect(find.text('One-Arm Cable Row'), findsNWidgets(2));
      expect(find.text('3 set × 10 reps per sisi'), findsOneWidget);
      expect(find.text('Gerakan baru: mulai ringan'), findsOneWidget);

      await tester.tap(find.text('Cable Curl (Straight Bar)'));
      await tester.pump();
      expect(find.text('One-Arm Cable Row'), findsNWidgets(2));
      await settleSnackBars(tester);
    });

    testWidgets('fits a small phone', (tester) async {
      await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
        size: const Size(360 * 2.625, 640 * 2.625),
      );
      await tester.tap(find.text('Mulai di Lat Pulldown'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('SET TERAKHIR'), findsOneWidget);
    });

    testWidgets('cardio day goes straight to the treadmill', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('sat')],
      );
      expect(find.text('Geser untuk simpan treadmill'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);

      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(repo.cardio['061'], 30);
      expect(repo.finished, [today]);
      expect(find.text('Latihan selesai!'), findsOneWidget);
    });
  });

  group('home', () {
    const pullA = SessionInfo(
      id: '2026-12-23',
      date: '2026-12-23',
      dayId: 'wed',
      title: 'Pull A',
    );
    const pullASet = LoggedSet(
      sessionId: '2026-12-23',
      date: '2026-12-23',
      exerciseCode: '031',
      setNumber: 1,
      weightKg: 50,
      reps: 12,
    );

    testWidgets('recommends the next day type and starts the picked one', (
      tester,
    ) async {
      final repo = await pump(
        tester,
        const TodayScreen(),
        sessions: const [pullA],
        sets: const [pullASet],
      );
      // After Pull comes Full Body.
      expect(find.text('PILIH LATIHAN'), findsOneWidget);
      expect(find.text('DISARANKAN'), findsOneWidget);
      expect(
        find.text('Latihan terakhir Pull A, jadi giliran Full Body.'),
        findsOneWidget,
      );
      expect(find.text('Full Body'), findsNWidgets(2)); // title + tile
      // 6 exercises (with the leg curl) + the treadmill; nothing to reset.
      expect(find.text('0/7'), findsOneWidget);
      expect(
        find.text('6 gerakan · 14 set · treadmill 20 mnt'),
        findsOneWidget,
      );
      expect(find.text('Reset'), findsNothing);
      expect(find.text('Push A'), findsOneWidget);
      expect(find.text('Pull B'), findsOneWidget);

      await tester.tap(find.text('Push A'));
      await tester.pumpAndSettle();
      expect(find.text('Push A'), findsNWidgets(2));
      expect(find.text('Varian'), findsOneWidget);

      await tester.tap(find.text('Mulai latihan'));
      await tester.pumpAndSettle();
      expect(repo.started, [today]);
      expect(repo.days, ['tue']);
      expect(find.text('SESSION'), findsOneWidget);
    });

    testWidgets('lists the last sessions with their day icon', (tester) async {
      await pump(
        tester,
        const TodayScreen(),
        sessions: const [pullA],
        sets: const [pullASet],
      );
      await tester.scrollUntilVisible(
        find.text('Pull A'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pull A'), findsOneWidget);
      expect(find.text('600'), findsWidgets);
      expect(find.bySemanticsLabel('Pull'), findsWidgets);
    });

    testWidgets('a started session with sets fixes the day type', (
      tester,
    ) async {
      await pump(
        tester,
        const TodayScreen(),
        sessions: [started('thu'), pullA],
        sets: const [
          pullASet,
          LoggedSet(
            sessionId: today,
            date: today,
            exerciseCode: '022',
            setNumber: 1,
            weightKg: 30,
            reps: 12,
          ),
        ],
      );
      expect(find.text('LATIHAN HARI INI'), findsOneWidget);
      expect(find.text('DISARANKAN'), findsNothing);
      expect(find.text('Push B'), findsWidgets);
      expect(find.text('1/6'), findsOneWidget);
      expect(find.text('Lanjutkan latihan'), findsOneWidget);
    });

    testWidgets('skipped exercises are not counted as logged', (tester) async {
      await pump(
        tester,
        const TodayScreen(),
        sessions: [
          started('thu', skipped: const {'030', '044'}),
          pullA,
        ],
        sets: const [
          pullASet,
          LoggedSet(
            sessionId: today,
            date: today,
            exerciseCode: '022',
            setNumber: 1,
            weightKg: 30,
            reps: 12,
          ),
        ],
      );
      expect(find.text('1/6'), findsOneWidget);
      expect(find.textContaining('2 dilewati'), findsOneWidget);
    });

    testWidgets('the treadmill is one step of the day', (tester) async {
      await pump(
        tester,
        const TodayScreen(),
        sessions: [started('thu')],
        sets: const [
          LoggedSet(
            sessionId: today,
            date: today,
            exerciseCode: '022',
            setNumber: 1,
            weightKg: 30,
            reps: 12,
          ),
        ],
        todayCardio: const {'062'},
      );
      expect(find.text('2/6'), findsOneWidget);
    });

    testWidgets('reset asks first, then deletes the day', (tester) async {
      final repo = await pump(
        tester,
        const TodayScreen(),
        sessions: [started('thu'), pullA],
        sets: const [
          pullASet,
          LoggedSet(
            sessionId: today,
            date: today,
            exerciseCode: '022',
            setNumber: 1,
            weightKg: 30,
            reps: 12,
          ),
        ],
      );
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(find.text('Reset latihan hari ini?'), findsOneWidget);

      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();
      expect(repo.resets, isEmpty);

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();
      expect(repo.resets, [today]);
      expect(find.text('Latihan hari ini direset'), findsOneWidget);
      await settleSnackBars(tester);
    });
  });
}
