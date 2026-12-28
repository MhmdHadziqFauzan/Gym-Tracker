import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'data/first_run.dart';
import 'firebase_options.dart';
import 'src/rust/frb_generated.dart';

/// Host of the local Firebase emulators for the integration test, e.g.
/// `--dart-define=FIREBASE_EMULATOR=10.0.2.2`. Empty = the real project.
const _emulator = String.fromEnvironment('FIREBASE_EMULATOR');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (kDebugMode && _emulator.isNotEmpty) {
    await FirebaseAuth.instance.useAuthEmulator(_emulator, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(_emulator, 8080);
  }
  // On Android the web OAuth client comes from google-services.json.
  await GoogleSignIn.instance.initialize();

  final firstRun = await FirstRun.load(
    signedIn: FirebaseAuth.instance.currentUser != null,
  );
  runApp(
    ProviderScope(
      overrides: [firstRunProvider.overrideWithValue(firstRun)],
      child: const GymTrackerApp(),
    ),
  );
}
