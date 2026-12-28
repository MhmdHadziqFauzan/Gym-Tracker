import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/widgets/swipe_to_confirm.dart';
import 'package:gymtracker/data/backup_repository.dart';
import 'package:gymtracker/main.dart' as app;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// The main flow on a device: sign in, start a workout, save an exercise and
/// see it in History. Runs against the local Firebase emulators only
/// (README, "Tests").
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const emulator = String.fromEnvironment('FIREBASE_EMULATOR');

  testWidgets('sign in, log an exercise, read it back', (tester) async {
    // Never touch the real project.
    expect(emulator, isNotEmpty, reason: 'needs --dart-define');

    /// The app keeps animating, so there is nothing to settle.
    Future<void> until(Finder finder) async {
      for (var i = 0; i < 150; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isNotEmpty) break;
      }
      expect(finder, findsWidgets);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await app.main();
    // Launch animation, then the welcome pages of a fresh install.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (find.text('Skip').evaluate().isNotEmpty) {
      await tester.tap(find.text('Skip'));
    }
    await until(find.text('Sign in (simulation)'));
    await tester.enterText(find.byType(TextField), 'Tester');
    await tester.ensureVisible(find.text('Sign in (simulation)'));
    await tester.tap(find.text('Sign in (simulation)'));

    await until(find.text('Start workout'));
    await tester.ensureVisible(find.text('Start workout'));
    await tester.tap(find.text('Start workout'));
    await until(find.textContaining('Start at'));
    await tester.tap(find.textContaining('Start at'));
    await until(find.byType(SwipeToConfirm));
    await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
    // The rest opens full screen by itself.
    await until(find.text('Minimize'));
    await tester.tap(find.text('Minimize'));
    await until(find.textContaining('1 of'));

    final uid = FirebaseAuth.instance.currentUser!.uid;
    final sets = await FirebaseFirestore.instance
        .collection('users/$uid/sets')
        .get();
    expect(sets.docs, isNotEmpty);

    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await until(find.text('History'));
    await tester.tap(find.text('History'));
    await until(find.text('kg volume'));

    // A backup brings the sets back after they are gone.
    final db = FirebaseFirestore.instance;
    final backup = BackupRepository(db);
    final json = await backup.export(uid, DateTime.now());
    for (final d in sets.docs) {
      await d.reference.delete();
    }
    final (_, checked) = await backup.check(json);
    backup.import(uid, checked);
    await db.waitForPendingWrites();
    final restored = await db.collection('users/$uid/sets').get();
    expect(
      {for (final d in restored.docs) d.id: d.data()},
      {for (final d in sets.docs) d.id: d.data()},
    );
  });
}
