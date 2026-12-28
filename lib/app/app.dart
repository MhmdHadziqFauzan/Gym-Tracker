import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/session/rest_timer.dart';
import 'launch_intro.dart';
import 'providers.dart';
import 'router.dart';
import 'theme.dart';

class GymTrackerApp extends ConsumerWidget {
  const GymTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Lives as long as the app, so it also runs after the login screen has
    // been closed by the redirect.
    ref.listen<AsyncValue<User?>>(authStateProvider, (previous, next) {
      final user = next.value;
      if (user == null) return;
      final before = previous?.value;
      final users = ref.read(userRepositoryProvider);
      // Seed the default program the first time a user signs in (spec 5.2).
      if (user.uid != before?.uid) {
        ref
            .read(programSeedProvider.future)
            .then((seed) => users.ensureSeeded(user, seed, DateTime.now()));
      }
      // Keep users/{uid}.displayName in step with the auth profile (the
      // simulation login sets the name right after signing in).
      final name = user.displayName;
      if (name != null && name.isNotEmpty && name != before?.displayName) {
        users.saveDisplayName(user.uid, name);
      }
    });

    // Android drops scheduled alarms on some updates: set the reminder again
    // on every start.
    ref.listen(userSettingsProvider, (previous, next) {
      final reminder = next.value?.reminder;
      if (previous?.value == null &&
          reminder != null &&
          reminder.weekdays.isNotEmpty) {
        ref.read(restAlertsProvider).setReminder(reminder);
      }
    });

    return MaterialApp.router(
      title: 'Gym-Tracker',
      debugShowCheckedModeBanner: false,
      theme: buildDarkTheme(),
      // No Android 12+ stretch on overscroll: the owner found the pages
      // turning "jelly" (2026-12-24). Lists still stop at their edges.
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        overscroll: false,
      ),
      builder: (context, child) => LaunchIntro(child: child!),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
