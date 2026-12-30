import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/rest_alerts.dart';
import 'rest_timer.dart';

/// Explains and opens the phone permission behind "Rest over" while another
/// app is open. Shown once when a session opens, and from Settings.
Future<void> showRestAccessSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceAlt,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => const _RestAccessSheet(),
    );

class _RestAccessSheet extends ConsumerStatefulWidget {
  const _RestAccessSheet();

  @override
  ConsumerState<_RestAccessSheet> createState() => _RestAccessSheetState();
}

class _RestAccessSheetState extends ConsumerState<_RestAccessSheet> {
  /// Longer than some phones (XOS) take to pause an app in the background.
  static const _testSeconds = 15;

  late final AppLifecycleListener _lifecycle;
  bool? _background;
  bool? _statusBar;
  String? _last;
  bool _testing = false;

  RestAlerts get _alerts => ref.read(restAlertsProvider);

  @override
  void initState() {
    super.initState();
    // Back from the phone's settings.
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final background = await _alerts.background();
    final statusBar = await _alerts.statusBar();
    final last = await _alerts.lastAlert();
    if (!mounted) return;
    setState(() {
      _background = background;
      _statusBar = statusBar;
      _last = last;
    });
  }

  void _test() {
    _alerts.start(
      endsAt: ref
          .read(clockProvider)()
          .add(const Duration(seconds: _testSeconds)),
      next: 'this was a test',
    );
    setState(() => _testing = true);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant);
    final background = _background;
    // A test would replace the real rest.
    final resting =
        (ref.watch(restTimerProvider)?.remaining(ref.read(clockProvider)()) ??
            Duration.zero) >
        Duration.zero;
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Text('Rest over, even in other apps', style: text.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Scrolling between sets? A pop-up tells you when to lift again. '
          'Some phones pause apps a few seconds after you leave, so allow '
          'Gym Tracker to keep running.',
          style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        _permission(
          title: 'Run without battery limits',
          why: 'Keeps the timer alive while you are elsewhere.',
          on: background,
          page: RestAccessPage.allowBackground,
        ),
        if (_statusBar case final on?)
          _permission(
            title: 'Countdown in the status bar',
            why: 'Shows the time left at the top of the screen.',
            on: on,
            page: RestAccessPage.statusBar,
          ),
        const SizedBox(height: 4),
        Text(
          'Still no pop-up? In App info, also turn on background usage and '
          'auto-start, if your phone has them.',
          style: muted,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _alerts.openAccess(RestAccessPage.appInfo),
            child: const Text('Open App info'),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: resting ? null : _test,
          icon: const Icon(Icons.notifications_active_outlined),
          label: const Text('Try it ($_testSeconds seconds)'),
        ),
        if (_testing) ...[
          const SizedBox(height: 8),
          Text(
            'Now open another app and wait for the pop-up.',
            textAlign: TextAlign.center,
            style: muted,
          ),
        ],
        if (_last case final last?) ...[
          const SizedBox(height: 8),
          Text('Last alert: $last.', textAlign: TextAlign.center, style: muted),
        ],
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(background ?? false ? 'Done' : 'Not now'),
        ),
      ],
    );
  }

  Widget _permission({
    required String title,
    required String why,
    required bool? on,
    required RestAccessPage page,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(why),
    trailing: switch (on) {
      null => null,
      true => const Icon(
        Icons.check_circle_rounded,
        color: AppColors.primary,
        semanticLabel: 'Allowed',
      ),
      false => FilledButton.tonal(
        onPressed: () => _alerts.openAccess(page),
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: const Text('Allow'),
      ),
    },
  );
}
