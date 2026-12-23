import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';
import 'router.dart';
import 'theme.dart';

class GymTrackerApp extends ConsumerWidget {
  const GymTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Seed the default program the first time a user signs in (spec 5.2).
    ref.listen<AsyncValue<User?>>(authStateProvider, (previous, next) {
      final user = next.value;
      if (user == null || user.uid == previous?.value?.uid) return;
      ref.read(programSeedProvider.future).then(
        (seed) => ref
            .read(userRepositoryProvider)
            .ensureSeeded(user, seed, DateTime.now()),
      );
    });

    return MaterialApp.router(
      title: 'Gym Tracker',
      debugShowCheckedModeBanner: false,
      theme: buildDarkTheme(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
