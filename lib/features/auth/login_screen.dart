import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/exercise_motion.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.showSimulation = kDebugMode});

  /// Username-only login for testing on the emulator. Debug builds only.
  final bool showSimulation;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _username = TextEditingController(text: 'Fauzan');
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      // On success the router redirects to /today.
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sign-in failed. Check your internet connection and try again.\n($e)',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithGoogle() =>
      _run(() => ref.read(authRepositoryProvider).signInWithGoogle());

  /// The name reaches Firestore through the app-level listener in app.dart:
  /// this screen is closed by the redirect as soon as sign-in succeeds.
  Future<void> _signInForSimulation() {
    final username = _username.text.trim();
    if (username.isEmpty) return Future.value();
    final auth = ref.read(authRepositoryProvider);
    return _run(() => auth.signInForSimulation(username));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(),
                    SizedBox(
                      height: widget.showSimulation ? 160 : 240,
                      child: const _MovingHero(),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Gym Tracker',
                      style: text.displaySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Log sets, weights and reps right at the gym.\n'
                      'Sign in once, then it works offline.',
                      style: text.bodyLarge?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const Spacer(),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _busy ? null : _signInWithGoogle,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                      ),
                      icon: const Icon(Icons.login),
                      label: const Text('Sign in with Google'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => context.go(Routes.catalog),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                      ),
                      child: const Text('Browse catalog'),
                    ),
                    if (widget.showSimulation) ...[
                      const SizedBox(height: 24),
                      _SimulationLogin(
                        controller: _username,
                        busy: _busy,
                        onSubmit: _signInForSimulation,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Exercises playing one after another.
class _MovingHero extends ConsumerStatefulWidget {
  const _MovingHero();

  @override
  ConsumerState<_MovingHero> createState() => _MovingHeroState();
}

class _MovingHeroState extends ConsumerState<_MovingHero> {
  static const _codes = ['022', '064', '003', '030'];
  Timer? _timer;
  int _index = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (Motion.loops(context)) {
      _timer = Timer.periodic(
        const Duration(seconds: 7),
        (_) => setState(() => _index = (_index + 1) % _codes.length),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exercise = ref
        .watch(catalogProvider)
        .value
        ?.exerciseByCode(_codes[_index]);
    return ExcludeSemantics(
      child: AnimatedSwitcher(
        duration: Motion.slow,
        child: exercise == null
            ? const SizedBox.expand()
            : ExerciseMotion(exercise, key: ValueKey(exercise.code)),
      ),
    );
  }
}

class _SimulationLogin extends StatelessWidget {
  const _SimulationLogin({
    required this.controller,
    required this.busy,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(
          color: AppColors.onSurfaceVariant.withValues(alpha: 0.4),
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Simulation mode (debug)', style: text.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Just a username, no password. Simulation data is kept apart from '
            'your Google account.',
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => onSubmit(),
            decoration: const InputDecoration(
              labelText: 'Username',
              prefixIcon: Icon(Icons.person_outline),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: busy ? null : onSubmit,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Sign in (simulation)'),
          ),
        ],
      ),
    );
  }
}
