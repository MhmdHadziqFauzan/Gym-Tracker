import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import 'rest_timer.dart';

/// A tap on "Rest over" goes on with the workout (owner, 2026-12-30). When it
/// is open already, the session page itself stops the rest.
class OpenedByAlert extends ConsumerStatefulWidget {
  const OpenedByAlert({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OpenedByAlert> createState() => _OpenedByAlertState();
}

class _OpenedByAlertState extends ConsumerState<OpenedByAlert> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (!mounted || !await ref.read(restAlertsProvider).openedByAlert()) return;
    if (!mounted) return;
    // Not loaded yet when the tap started the app.
    await ref.read(recentSessionsProvider.future);
    if (!mounted) return;
    final session = ref.read(todaySessionProvider);
    if (session == null ||
        session.isRest ||
        session.isFinished ||
        session.isPaused) {
      return;
    }
    final router = GoRouter.of(context);
    final open = router.routerDelegate.currentConfiguration.matches.any(
      (m) => m.matchedLocation == Routes.session,
    );
    if (!open) router.push(Routes.session);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
