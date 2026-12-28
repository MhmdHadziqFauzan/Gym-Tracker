import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';

/// "Add exercise" (owner, 2026-12-24 and 2026-12-28): pick a machine first,
/// then one of its variations. [groups] are the exercises that can be added,
/// per equipment. Returns `null` when closed.
Future<Exercise?> showAddExerciseSheet(
  BuildContext context, {
  required List<(Equipment, List<Exercise>)> groups,
  String note = 'Only for today\'s session. Your program stays the same.',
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
        _AddExercise(groups: groups, note: note, controller: controller),
  ),
);

class _AddExercise extends StatefulWidget {
  const _AddExercise({
    required this.groups,
    required this.note,
    required this.controller,
  });

  final List<(Equipment, List<Exercise>)> groups;
  final String note;
  final ScrollController controller;

  @override
  State<_AddExercise> createState() => _AddExerciseState();
}

class _AddExerciseState extends State<_AddExercise> {
  final _search = TextEditingController();

  /// The chosen machine; `null` = still choosing one.
  String? _equipmentId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(String? equipmentId) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    if (widget.controller.hasClients) widget.controller.jumpTo(0);
    setState(() => _equipmentId = equipmentId);
  }

  /// A machine matches by its own name or by one of its exercises.
  bool _matches(Equipment eq, List<Exercise> list) {
    final q = _search.text.trim().toLowerCase();
    return q.isEmpty ||
        eq.name.toLowerCase().contains(q) ||
        list.any(
          (x) =>
              x.code.contains(q) ||
              x.name.toLowerCase().contains(q) ||
              x.note.toLowerCase().contains(q),
        );
  }

  @override
  Widget build(BuildContext context) {
    final picked = widget.groups
        .where((g) => g.$1.id == _equipmentId)
        .firstOrNull;
    return PopScope(
      // Back goes from the variations to the machines, then closes.
      canPop: picked == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _open(null);
      },
      // No cross-fade: both steps scroll with the sheet's one controller.
      child: picked == null ? _machines() : _variations(picked.$1, picked.$2),
    );
  }

  Widget _machines() {
    final text = Theme.of(context).textTheme;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final groups = [
      for (final g in widget.groups)
        if (_matches(g.$1, g.$2)) g,
    ];
    return Column(
      key: const ValueKey('machines'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('Pick a machine', style: text.headlineSmall),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text(
            widget.note,
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search machine, exercise or muscle',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: groups.isEmpty
              ? Center(
                  child: Text(
                    'No matching machines.',
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                )
              : GridView.builder(
                  controller: widget.controller,
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottom),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    // Two lines of name plus the count, also in large text.
                    mainAxisExtent:
                        124 + MediaQuery.textScalerOf(context).scale(64),
                  ),
                  itemCount: groups.length,
                  itemBuilder: (context, i) => FadeSlideIn(
                    index: i.clamp(0, 6),
                    child: _MachineCard(
                      equipment: groups[i].$1,
                      count: groups[i].$2.length,
                      onTap: () => _open(groups[i].$1.id),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _variations(Equipment equipment, List<Exercise> list) {
    final text = Theme.of(context).textTheme;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(
      key: const ValueKey('variations'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 20, 12),
          child: Row(
            children: [
              IconButton(
                onPressed: () => _open(null),
                tooltip: 'Back to machines',
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              SizedBox(
                width: 48,
                height: 48,
                child: SvgPicture.asset(equipment.artAsset),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      equipment.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleLarge,
                    ),
                    Text(
                      'Pick a variation',
                      style: text.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: widget.controller,
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
            children: [
              for (final (i, x) in list.indexed)
                FadeSlideIn(
                  index: i.clamp(0, 6),
                  child: _ExerciseRow(exercise: x),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MachineCard extends StatelessWidget {
  const _MachineCard({
    required this.equipment,
    required this.count,
    required this.onTap,
  });

  final Equipment equipment;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      semanticLabel: '${equipment.name}, ${plural(count, 'variation')}',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Center(child: SvgPicture.asset(equipment.artAsset)),
            ),
            const SizedBox(height: 8),
            Text(
              equipment.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.titleSmall,
            ),
            Text(
              plural(count, 'variation'),
              maxLines: 1,
              style: text.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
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
