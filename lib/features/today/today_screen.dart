import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/catalog.dart';
import '../../domain/program.dart';

/// M1 version of "Hari Ini": shows today's program from Firestore. Starting a
/// session comes in M3.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(todayProgramProvider);
    final catalog = ref.watch(catalogProvider).value;
    final weekday = DateTime.now().weekday;
    final name = ref.watch(authStateProvider).value?.displayName;

    return Scaffold(
      appBar: AppBar(
        title: Text('Hari Ini · ${ProgramDay.weekdayName(weekday)}'),
        actions: [
          if (program.value case final snapshot?)
            _SyncBadge(pending: snapshot.hasPendingWrites),
          PopupMenuButton<String>(
            onSelected: (_) => ref.read(authRepositoryProvider).signOut(),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'logout', child: Text('Keluar')),
            ],
          ),
        ],
      ),
      body: program.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Message('Gagal memuat program.\n$e'),
        data: (snapshot) {
          final day = snapshot?.day;
          if (day == null || catalog == null) {
            return const _Message('Menyiapkan program latihan...');
          }
          if (day.isRestDay) {
            return const _Message('Hari ini istirahat. Sampai besok!');
          }
          return _DayView(day: day, catalog: catalog, name: name);
        },
      ),
    );
  }
}

class _DayView extends StatelessWidget {
  const _DayView({required this.day, required this.catalog, this.name});

  final ProgramDay day;
  final Catalog catalog;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final treadmill = day.treadmill;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (name != null && name!.isNotEmpty)
          Text(
            "Halo, $name",
            style: text.titleMedium?.copyWith(color: AppColors.muted),
          ),
        Text(day.title, style: text.headlineMedium),
        const SizedBox(height: 16),
        for (final item in day.exercises)
          if (catalog.exerciseByCode(item.exerciseCode) case final exercise?)
            _ExerciseRow(
              equipment: catalog.equipmentById(exercise.equipmentId)!,
              exercise: exercise,
              subtitle: item.targetLabel,
            ),
        if (treadmill != null)
          if (catalog.exerciseByCode(treadmill.exerciseCode) case final walk?)
            _ExerciseRow(
              equipment: catalog.equipmentById(walk.equipmentId)!,
              exercise: walk,
              subtitle: '${treadmill.minutes} menit',
            ),
      ],
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({
    required this.equipment,
    required this.exercise,
    required this.subtitle,
  });

  final Equipment equipment;
  final Exercise exercise;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SvgPicture.asset(equipment.artAsset, width: 56, height: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${exercise.code} · ${exercise.name}',
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: text.bodyMedium?.copyWith(color: AppColors.lime),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Tersimpan di HP" until Firestore confirms the write, then "Tersinkron".
class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.pending});

  final bool pending;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: pending ? 'Tersimpan di HP' : 'Tersinkron',
      child: Icon(
        pending ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined,
        color: pending ? AppColors.muted : AppColors.lime,
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
}
