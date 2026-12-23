import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/providers.dart';
import 'package:gymtracker/data/seed_repository.dart';
import 'package:gymtracker/domain/catalog.dart';
import 'package:gymtracker/features/catalog/catalog_screen.dart';
import 'package:material_ui/material_ui.dart';

/// The catalog only reads bundled assets, so it can be tested without
/// Firebase. The real seed data is loaded once and injected.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(
    () async => catalog = await SeedRepository(rootBundle).loadCatalog(),
  );

  Future<void> pumpCatalog(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [catalogProvider.overrideWith((ref) async => catalog)],
        child: const MaterialApp(home: CatalogScreen()),
      ),
    );
    await tester.pump();
  }

  testWidgets('catalog shows equipment grid', (tester) async {
    await pumpCatalog(tester);
    expect(find.text('Katalog'), findsOneWidget);
    expect(find.text('Lat Pulldown'), findsOneWidget);
    expect(find.text('E01 · 001-005'), findsOneWidget);
  });

  testWidgets('search by code shows the matching exercise', (tester) async {
    await pumpCatalog(tester);
    await tester.enterText(find.byType(TextField), '022');
    await tester.pump();
    expect(find.text('022 · Seated Chest Press'), findsOneWidget);
    expect(find.text('Lat Pulldown'), findsNothing);
  });

  testWidgets('search without matches says so', (tester) async {
    await pumpCatalog(tester);
    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pump();
    expect(find.text('Tidak ada gerakan yang cocok.'), findsOneWidget);
  });
}
