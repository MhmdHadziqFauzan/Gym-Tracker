import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/body_map.dart';
import '../../app/widgets/exercise_motion.dart';
import '../../app/widgets/motion.dart';
import '../../domain/body_weight.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';
import '../../src/rust/api/model.dart' as core;
import '../body_weight/weight_chart.dart';
import '../session/rest_bubble.dart';

/// One exercise: the moving picture, the muscles it trains, strength over
/// time and every logged session. The catalog is open to everyone, so
/// without a login the history is just empty.
class ExerciseDetailScreen extends ConsumerWidget {
  const ExerciseDetailScreen({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider).value;
    final exercise = catalog?.exerciseByCode(code);
    if (catalog == null || exercise == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(catalog == null ? 'Loading...' : 'Exercise not found.'),
        ),
      );
    }
    final text = Theme.of(context).textTheme;
    final equipment = catalog.equipmentById(exercise.equipmentId);
    final stats = ref.watch(exerciseStatsProvider(code)).value;
    final sets = ref.watch(exerciseSetsProvider(code));
    final byDate = <String, List<LoggedSet>>{};
    for (final s in sets.reversed) {
      (byDate[s.date] ??= []).insert(0, s);
    }
    var i = 0;
    return Scaffold(
      appBar: AppBar(title: Text(exercise.name)),
      floatingActionButton: const RestBubble(),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          FadeSlideIn(
            index: i++,
            child: AspectRatio(
              aspectRatio: 1.15,
              child: ExerciseMotion(exercise),
            ),
          ),
          FadeSlideIn(
            index: i++,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Tag.primary(exercise.code),
                Tag(exercise.kind.label.toUpperCase()),
                if (equipment != null) Tag(equipment.name.toUpperCase()),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            exercise.note,
            style: text.bodyLarge?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          FadeSlideIn(
            index: i++,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Muscles', style: text.titleLarge),
                    const SizedBox(height: 12),
                    BodyMap(
                      height: 210,
                      semanticLabel:
                          'Trains ${exercise.primary.map(muscleName).join(', ')}',
                      colorOf: (m) => exercise.primary.contains(m)
                          ? AppColors.primary
                          : exercise.secondary.contains(m)
                          ? AppColors.chart[2]
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _MuscleLine(
                      color: AppColors.primary,
                      label: 'Main',
                      muscles: exercise.primary,
                    ),
                    if (exercise.secondary.isNotEmpty)
                      _MuscleLine(
                        color: AppColors.chart[2],
                        label: 'Helping',
                        muscles: exercise.secondary,
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (stats != null && stats.points.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: _Best(
                    label: 'Heaviest set',
                    value: formatKg(stats.bestWeightKg!),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Best(
                    label: 'Estimated 1 rep max',
                    value: formatKg(
                      double.parse(stats.bestE1RmKg!.toStringAsFixed(1)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            StrengthCard(name: exercise.name, stats: stats),
          ] else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Log this exercise in a workout and its strength curve '
                  'shows up here.',
                  style: text.bodyMedium?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          if (byDate.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Sessions', style: text.titleLarge),
            const SizedBox(height: 8),
            for (final e in byDate.entries.take(20))
              ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () =>
                    context.push(Routes.historyDetail(e.value.first.sessionId)),
                title: Text(formatShortDate(parseIsoDate(e.key))),
                subtitle: Text(
                  e.value
                      .map(
                        (s) =>
                            '${s.weightKg == null ? '–' : formatNumber(s.weightKg!)}'
                            ' × ${s.reps ?? '–'}',
                      )
                      .join('   '),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
          ],
        ],
      ),
    );
  }
}

/// Estimated one-rep max per day as a line.
class StrengthCard extends StatelessWidget {
  const StrengthCard({super.key, required this.name, required this.stats});

  final String name;
  final core.ExerciseStats stats;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Strength', style: text.titleLarge),
            Text(
              'Estimated 1 rep max in kg, from your best set of the day',
              style: text.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            WeightChart(
              label: 'Strength chart of $name',
              entries: [
                for (final p in stats.points)
                  BodyWeightEntry(
                    date: p.date,
                    weightKg: BodyWeightEntry.round(p.bestE1RmKg),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Best extends StatelessWidget {
  const _Best({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(child: Text(value, style: text.headlineMedium)),
            Text(
              label,
              style: text.labelMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MuscleLine extends StatelessWidget {
  const _MuscleLine({
    required this.color,
    required this.label,
    required this.muscles,
  });

  final Color color;
  final String label;
  final List<core.Muscle> muscles;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text('$label: ${muscles.map(muscleName).join(', ')}')),
      ],
    ),
  );
}
