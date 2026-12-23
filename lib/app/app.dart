import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Root widget. The values are passed in (not read here) so widget tests can
/// run without the native Rust library or Firebase.
class GymTrackerApp extends StatelessWidget {
  const GymTrackerApp({
    super.key,
    required this.rustGreeting,
    required this.firebaseProjectId,
  });

  final String rustGreeting;
  final String firebaseProjectId;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gym Tracker',
      debugShowCheckedModeBanner: false,
      theme: buildDarkTheme(),
      home: FoundationScreen(
        rustGreeting: rustGreeting,
        firebaseProjectId: firebaseProjectId,
      ),
    );
  }
}

/// Temporary M0 screen: proves that Flutter, Rust and Firebase are wired up.
class FoundationScreen extends StatelessWidget {
  const FoundationScreen({
    super.key,
    required this.rustGreeting,
    required this.firebaseProjectId,
  });

  final String rustGreeting;
  final String firebaseProjectId;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              Text('Gym Tracker', style: text.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Fondasi M0',
                style: text.bodyLarge?.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 32),
              _StatusTile(
                icon: Icons.memory,
                label: 'Rust',
                value: rustGreeting,
              ),
              const SizedBox(height: 12),
              _StatusTile(
                icon: Icons.cloud_done_outlined,
                label: 'Firebase',
                value: 'Terhubung ke $firebaseProjectId',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.lime, size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: text.labelLarge?.copyWith(color: AppColors.muted),
                ),
                const SizedBox(height: 2),
                Text(value, style: text.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
