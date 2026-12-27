import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/catalog.dart';

/// "Tambah gerakan" (owner, 2026-12-24): pick any lifting exercise from the
/// catalog for today's session. [groups] are the exercises that can be
/// added, per equipment. Returns `null` when closed.
Future<Exercise?> showAddExerciseSheet(
  BuildContext context, {
  required List<(Equipment, List<Exercise>)> groups,
}) => showModalBottomSheet<Exercise>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  backgroundColor: AppColors.surfaceAlt,
  showDragHandle: true,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.86,
    minChildSize: 0.5,
    maxChildSize: 0.95,
    builder: (context, controller) =>
        _AddExerciseList(groups: groups, controller: controller),
  ),
);

class _AddExerciseList extends StatefulWidget {
  const _AddExerciseList({required this.groups, required this.controller});

  final List<(Equipment, List<Exercise>)> groups;
  final ScrollController controller;

  @override
  State<_AddExerciseList> createState() => _AddExerciseListState();
}

class _AddExerciseListState extends State<_AddExerciseList> {
  String _query = '';

  bool _matches(Exercise x, Equipment eq) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty ||
        x.code.contains(q) ||
        x.name.toLowerCase().contains(q) ||
        x.note.toLowerCase().contains(q) ||
        eq.name.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final groups = [
      for (final (eq, list) in widget.groups)
        if (list.where((x) => _matches(x, eq)).toList() case final hits
            when hits.isNotEmpty)
          (eq, hits),
    ];
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('Add exercise', style: text.headlineSmall),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text(
            'Only for today\'s session. Your program stays the same.',
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search code, name or muscle',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: groups.isEmpty
              ? Center(
                  child: Text(
                    'No matching exercises.',
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView(
                  controller: widget.controller,
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + bottom),
                  children: [
                    for (final (eq, list) in groups) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              height: 28,
                              child: SvgPicture.asset(eq.artAsset),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                eq.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelLarge?.copyWith(
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final x in list) _ExerciseRow(exercise: x),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({required this.exercise});

  final Exercise exercise;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surfaceMuted.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.pop(context, exercise),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SvgPicture.asset(exercise.illustrationAsset),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${exercise.code} · ${exercise.name}',
                        style: text.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        exercise.note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.add_circle_rounded, color: AppColors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
