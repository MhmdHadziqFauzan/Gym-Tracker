/// Opens every screen of the whole app with demo data. With the environment
/// variable SCREENSHOTS set to a folder it also saves them as PNG:
/// `SCREENSHOTS=docs/screenshots flutter test test/app_screens_test.dart`
@TestOn('vm')
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/app.dart';
import 'package:gymtracker/app/router.dart';
import 'package:gymtracker/app/theme.dart';
import 'package:gymtracker/app/widgets/swipe_to_confirm.dart';
import 'package:gymtracker/features/session/rest_timer.dart';
import 'package:material_ui/material_ui.dart';

import 'support/demo.dart';
import 'support/rust_host.dart';

final _folder = Platform.environment['SCREENSHOTS'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initRustHost();
    if (_folder == null) return;
    // Tests use a placeholder font unless the real ones are loaded.
    final flutter = Platform.environment['FLUTTER_ROOT'] ?? 'C:/dev/flutter';
    final fonts = '$flutter/bin/cache/artifacts/material_fonts';
    Future<ByteData> read(String path) async =>
        ByteData.sublistView(await File(path).readAsBytes());
    for (final (family, files) in [
      (
        'Roboto',
        [
          '$fonts/roboto-regular.ttf',
          '$fonts/roboto-medium.ttf',
          '$fonts/roboto-bold.ttf',
        ],
      ),
      ('MaterialIcons', ['$fonts/materialicons-regular.otf']),
      ('Archivo', ['assets/fonts/Archivo.ttf']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(read(f));
      }
      await loader.load();
    }
  });

  final boundary = GlobalKey();

  Future<ProviderContainer> open(
    WidgetTester tester,
    Demo demo,
    String route, {
    bool signedIn = true,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: demo.app(UniqueKey(), signedIn: signedIn),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GymTrackerApp)),
    );
    container.read(routerProvider).go(route);
    // Assets and the Rust core answer outside the fake clock.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
    }
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    if (_folder == null) return;
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: 1.4);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$_folder/$name.png').create(recursive: true);
      await File('$_folder/$name.png').writeAsBytes(png!.buffer.asUint8List());
    });
  }

  for (final (name, route, today) in [
    ('today', '/today', null),
    ('today-done', '/today', 'finished'),
    ('history', '/history', null),
    ('progress', '/progress', null),
    ('weight', '/weight', null),
    ('catalog', '/catalog', null),
    ('equipment', '/catalog/E01', null),
    ('exercise', '/exercise/022', null),
    ('settings', '/settings', null),
    ('program-day', '/settings/program/thu', null),
    ('session', '/session', 'started'),
    ('summary', '/session', 'finished'),
    ('session-detail', '/history/2026-12-22', null),
  ]) {
    testWidgets('$name opens and scrolls without errors', (tester) async {
      final demo = (await tester.runAsync(() => Demo.load(today: today)))!;
      await open(tester, demo, route);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await shoot(tester, name);

      final list = find.byType(Scrollable);
      if (list.evaluate().isNotEmpty) {
        await tester.fling(list.first, const Offset(0, -900), 2000);
        await tester.pumpAndSettle();
        await shoot(tester, '$name-2');
        await tester.fling(list.first, const Offset(0, -2500), 5000);
        await tester.pumpAndSettle();
        await shoot(tester, '$name-3');
      }
    });

    testWidgets('$name fits large text', (tester) async {
      final demo = (await tester.runAsync(() => Demo.load(today: today)))!;
      await open(tester, demo, route, textScale: 1.3);
    });
  }

  testWidgets('login', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/login', signedIn: false);
    expect(find.text('Sign in with Google'), findsOneWidget);
    await shoot(tester, 'login');
  });

  testWidgets('full-screen rest timer', (tester) async {
    final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
    final container = await open(tester, demo, '/session');
    container
        .read(restTimerProvider.notifier)
        .start(120, next: 'Seated Chest Press, set 2');
    await tester.pump();
    await tester.pump(Motion.slow);
    await shoot(tester, 'session-rest');
    await tester.tap(find.byType(RestBanner));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2:00'), findsWidgets);
    await shoot(tester, 'rest');
    await tester.tap(find.text('Skip rest'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Skip rest'), findsNothing);
    expect(container.read(restTimerProvider), isNull);
  });

  testWidgets('warm-up sheet and record animation', (tester) async {
    final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
    await open(tester, demo, '/session');
    await tester.tap(find.textContaining('Start at'));
    await tester.pumpAndSettle();
    await shoot(tester, 'stage');
    await tester.tap(find.textContaining('Warm-up'));
    await tester.pumpAndSettle();
    expect(find.text('Warm-up'), findsWidgets);
    await shoot(tester, 'warmup');
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();

    // The best values come from the Rust core, outside the fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    // Heavier than ever: saving celebrates and still logs the sets.
    await tester.tap(find.bySemanticsLabel(RegExp('^Increase')).first);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('New record!'), findsOneWidget);
    await shoot(tester, 'record');
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('New record!'), findsNothing);
    expect(demo.repo.logged, isNotEmpty);
    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('settings write only what changed', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/settings');
    await tester.tap(find.byType(Switch).first);
    await tester.tap(find.text('90 s'));
    await tester.pumpAndSettle();
    expect(demo.users.settings, [
      {'keepScreenOn': false},
      {'restSeconds': 90},
    ]);
  });

  testWidgets('protein is added with one tap', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/today');
    await tester.scrollUntilVisible(
      find.text('+25'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('+25'));
    await tester.pump();
    expect(demo.nutrition.added, [(25, 0)]);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });
}
