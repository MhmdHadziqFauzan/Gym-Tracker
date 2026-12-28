import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/login_screen.dart';
import '../features/body_weight/body_weight_screen.dart';
import '../features/catalog/catalog_screen.dart';
import '../features/catalog/equipment_detail_screen.dart';
import '../features/exercise/exercise_detail_screen.dart';
import '../features/history/history_screen.dart';
import '../features/history/session_detail_screen.dart';
import '../features/progress/progress_screen.dart';
import '../features/session/session_screen.dart';
import '../features/settings/program_editor_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/today/today_screen.dart';
import '../features/welcome/welcome_screen.dart';
import 'home_shell.dart';
import 'providers.dart';
import 'theme.dart';

abstract final class Routes {
  static const welcome = '/welcome';
  static const login = '/login';
  static const today = '/today';
  static const catalog = '/catalog';
  static const session = '/session';
  static const settings = '/settings';
  static const history = '/history';
  static const progress = '/progress';
  static const bodyWeight = '/weight';
  static String exercise(String code) => '/exercise/$code';
  static String editDay(String dayId) => '$settings/program/$dayId';
  static String historyDetail(String sessionId) => '$history/$sessionId';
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
      final private =
          location.startsWith(Routes.today) ||
          location.startsWith(Routes.session) ||
          location.startsWith(Routes.settings) ||
          location.startsWith(Routes.history) ||
          location.startsWith(Routes.progress) ||
          location.startsWith(Routes.bodyWeight);
      if (!signedIn && (private || location == Routes.login)) {
        // New users see the welcome pages first.
        if (!ref.read(firstRunProvider).welcomeSeen) return Routes.welcome;
        return private ? Routes.login : null;
      }
      if (signedIn && location == Routes.login) return Routes.today;
      return null;
    },
    routes: [
      GoRoute(
        path: Routes.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: Routes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      // Full screen, outside the tab shell.
      GoRoute(
        path: Routes.session,
        builder: (context, state) => const SessionScreen(),
      ),
      GoRoute(
        path: Routes.settings,
        builder: (context, state) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'program/:dayId',
            builder: (context, state) =>
                ProgramEditorScreen(dayId: state.pathParameters['dayId']!),
          ),
        ],
      ),
      GoRoute(
        path: '/exercise/:code',
        builder: (context, state) =>
            ExerciseDetailScreen(code: state.pathParameters['code']!),
      ),
      GoRoute(
        path: '${Routes.history}/:sessionId',
        builder: (context, state) =>
            SessionDetailScreen(sessionId: state.pathParameters['sessionId']!),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            HomeShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: Routes.today,
            pageBuilder: (context, state) => _tab(state, const TodayScreen()),
          ),
          GoRoute(
            path: Routes.history,
            pageBuilder: (context, state) => _tab(state, const HistoryScreen()),
          ),
          GoRoute(
            path: Routes.progress,
            pageBuilder: (context, state) =>
                _tab(state, const ProgressScreen()),
          ),
          GoRoute(
            path: Routes.bodyWeight,
            pageBuilder: (context, state) =>
                _tab(state, const BodyWeightScreen()),
          ),
          GoRoute(
            path: Routes.catalog,
            pageBuilder: (context, state) => _tab(state, const CatalogScreen()),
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

int _lastTab = 0;
double _tabDirection = 1;

/// A tab page that glides in from the side its tab is on.
Page<void> _tab(GoRouterState state, Widget child) {
  final index = HomeShell.indexOf(state.matchedLocation);
  if (index != _lastTab) {
    _tabDirection = index > _lastTab ? 1 : -1;
    _lastTab = index;
  }
  final from = Offset(0.12 * _tabDirection, 0);
  return CustomTransitionPage(
    key: state.pageKey,
    child: child,
    transitionDuration: Motion.slow,
    reverseTransitionDuration: Motion.normal,
    transitionsBuilder: (context, animation, secondary, child) {
      if (Motion.reduced(context)) return child;
      final a = CurvedAnimation(parent: animation, curve: Motion.curve);
      return FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: from, end: Offset.zero).animate(a),
          child: child,
        ),
      );
    },
  );
}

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
