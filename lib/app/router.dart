import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/login_screen.dart';
import '../features/catalog/catalog_screen.dart';
import '../features/catalog/equipment_detail_screen.dart';
import '../features/today/today_screen.dart';
import 'home_shell.dart';
import 'providers.dart';

abstract final class Routes {
  static const login = '/login';
  static const today = '/today';
  static const catalog = '/catalog';
  static String equipment(String id) => '/catalog/$id';
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final refresh = _StreamListenable(auth.authStateChanges());
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: Routes.today,
    refreshListenable: refresh,
    redirect: (context, state) {
      final signedIn = auth.currentUser != null;
      final location = state.matchedLocation;
      // The catalog is available without signing in (spec 7.0).
      if (!signedIn && location.startsWith(Routes.today)) return Routes.login;
      if (signedIn && location == Routes.login) return Routes.today;
      return null;
    },
    routes: [
      GoRoute(
        path: Routes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            HomeShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: Routes.today,
            builder: (context, state) => const TodayScreen(),
          ),
          GoRoute(
            path: Routes.catalog,
            builder: (context, state) => const CatalogScreen(),
            routes: [
              GoRoute(
                path: ':equipmentId',
                builder: (context, state) => EquipmentDetailScreen(
                  equipmentId: state.pathParameters['equipmentId']!,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// Re-runs the router redirect whenever the sign-in state changes.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<User?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<User?> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
