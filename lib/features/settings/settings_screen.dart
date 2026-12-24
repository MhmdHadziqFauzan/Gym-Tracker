import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/session.dart';

/// Pengaturan, minimal version for M3: the rest timer length (owner,
/// 2026-12-23: 60 / 90 / 120 / 180 s) and signing out. The full settings
/// (program editor, weight steps, backup) come in M5.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final settings = ref.watch(userSettingsProvider).value;
    final rest = settings?.restSeconds;
    final name = ref.watch(authStateProvider).value?.displayName;

    void save(int? seconds) {
      final uid = ref.read(uidProvider);
      if (uid == null) return;
      ref.read(userRepositoryProvider).saveRestSeconds(uid, seconds);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text('Waktu istirahat', style: text.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Lama timer istirahat setelah tiap set. Timer tetap berjalan saat '
            'layar mati dan memberi notifikasi saat habis.',
            style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in UserSettings.restChoices)
                ChoiceChip(
                  label: Text('$s dtk'),
                  selected: rest == s,
                  onSelected: settings == null ? null : (_) => save(s),
                ),
              ChoiceChip(
                label: const Text('Ikuti program'),
                selected: settings != null && rest == null,
                onSelected: settings == null ? null : (_) => save(null),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            rest == null
                ? 'Ikuti program: compound 120 dtk, isolasi 60 dtk, core 45 dtk.'
                : 'Semua gerakan memakai $rest detik.',
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 32),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline_rounded),
            title: Text(name == null || name.isEmpty ? 'Akun' : name),
            subtitle: const Text('Program lengkap & backup menyusul (M5)'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout_rounded, color: AppColors.error),
            title: const Text('Keluar'),
            onTap: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
    );
  }
}
