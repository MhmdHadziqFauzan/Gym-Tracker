import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home_shell.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/widgets/motion.dart';
import '../../app/theme.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';

/// Equipment detail: front view of the machine in the header (shared-element
/// transition from the grid), then every exercise with its illustration.
class EquipmentDetailScreen extends ConsumerWidget {
  const EquipmentDetailScreen({super.key, required this.equipmentId});

  final String equipmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider).value;
    final equipment = catalog?.equipmentById(equipmentId);
    if (catalog == null || equipment == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            catalog == null ? 'Loading...' : 'Machine $equipmentId not found.',
          ),
        ),
      );
    }
    final text = Theme.of(context).textTheme;
    final exercises = catalog.exercisesOf(equipment.id);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Hero(
              tag: 'equipment-art-${equipment.id}',
              child: SvgPicture.asset(
                equipment.artAsset,
                width: 44,
                height: 44,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(equipment.name, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, HomeShell.bottomInset(context)),
        children: [
          Text(
            '${equipment.id} · ${equipment.loadType.label} · '
            '${plural(exercises.length, 'exercise')}',
            style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          for (final exercise in exercises)
            _ExerciseCard(
              exercise: exercise,
              loadType: catalog.loadTypeOf(exercise),
              equipmentLoadType: equipment.loadType,
            ),
        ],
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    required this.exercise,
    required this.loadType,
    required this.equipmentLoadType,
  });

  final Exercise exercise;
  final LoadType loadType;
  final LoadType equipmentLoadType;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Pressable(
      onTap: () => context.push(Routes.exercise(exercise.code)),
      semanticLabel: exercise.name,
      child: Card(
        color: AppColors.surfaceAlt,
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1.4,
                child: SvgPicture.asset(exercise.illustrationAsset),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _Chip(exercise.code, color: AppColors.primary),
                  const SizedBox(width: 8),
                  _Chip(exercise.kind.label, color: AppColors.onSurfaceVariant),
                  if (loadType != equipmentLoadType) ...[
                    const SizedBox(width: 8),
                    _Chip(loadType.label, color: AppColors.primaryDim),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(exercise.name, style: text.titleLarge),
              const SizedBox(height: 4),
              Text(
                exercise.note,
                style: text.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, {required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      border: Border.all(color: color),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
    ),
  );
}
