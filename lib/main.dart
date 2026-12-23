import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'firebase_options.dart';
import 'src/rust/frb_generated.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // On Android the web OAuth client comes from google-services.json.
  await GoogleSignIn.instance.initialize();

  runApp(const ProviderScope(child: GymTrackerApp()));
}
