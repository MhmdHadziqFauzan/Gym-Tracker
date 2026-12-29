import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../src/rust/api/model.dart' as core;

/// "Track your progressive overload" (owner, 2026-12-29): every machine used,
/// with the weight each exercise is at. A last set heavier than the first
/// counts as overload. Fills itself from the logged sets.
class OverloadSection extends StatefulWidget {
  const OverloadSection({
    super.key,
    required this.entries,
    required this.catalog,
  });

  /// Latest trained first.
  final List<core.OverloadEntry> entries;
  final Catalog catalog;

  /// Machines shown before "Show all".
  static const shown = 5;

  @override
  State<OverloadSection> createState() => _OverloadSectionState();
}

class _OverloadSectionState extends State<OverloadSection> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant);
    final machines = <String, List<(Exercise, core.OverloadEntry)>>{};
    for (final e in widget.entries) {
      final exercise = widget.catalog.exerciseByCode(e.exerciseCode);
      if (exercise == null) continue;
      (machines[exercise.equipmentId] ??= []).add((exercise, e));
    }
    final total = widget.entries.fold(0, (n, e) => n + e.overloadCount);
    final shown = _all
        ? machines.entries
        : machines.entries.take(OverloadSection.shown);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Track your progressive overload', style: text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Counts when your last set is heavier than your first. '
              'Fills itself after every workout.',
              style: muted,
            ),
            const SizedBox(height: 12),
            Tag.primary(
              '${plural(total, 'overload')} so far',
              icon: Icons.trending_up_rounded,
            ),
            for (final MapEntry(key: id, value: list) in shown) ...[
              const Divider(height: 28, color: AppColors.surfaceMuted),
              _Machine(widget.catalog.equipmentById(id), list),
            ],
            if (machines.length > OverloadSection.shown)
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _all = !_all),
                  child: Text(
                    _all ? 'Show less' : 'Show all ${machines.length} machines',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Machine extends StatelessWidget {
  const _Machine(this.equipment, this.exercises);

  final Equipment? equipment;
  final List<(Exercise, core.OverloadEntry)> exercises;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surfaceMuted,
              ),
              child: equipment == null
                  ? null
                  : SvgPicture.asset(equipment!.artAsset),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                equipment?.name ?? '',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        for (final (exercise, entry) in exercises)
          _row(context, exercise, entry),
      ],
    );
  }

  Widget _row(BuildContext context, Exercise exercise, core.OverloadEntry e) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant);
    final weight = text.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
      color: e.overloaded ? AppColors.primary : null,
    );
    return Pressable(
      onTap: () => context.push(Routes.exercise(exercise.code)),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(exercise.name, style: text.bodyLarge),
                  Text(
                    [
                      formatShortDate(parseIsoDate(e.date)),
                      if (e.overloadCount > 0)
                        plural(e.overloadCount, 'overload'),
                    ].join(' · '),
                    style: muted,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (e.overloaded) ...[
                      Text(formatNumber(e.firstKg), style: weight),
                      Icon(
                        Icons.arrow_right_alt_rounded,
                        size: 22,
                        color: weight?.color,
                        semanticLabel: 'to',
                      ),
                    ],
                    Text(formatKg(e.lastKg), style: weight),
                  ],
                ),
                Text('Heaviest ${formatKg(e.bestKg)}', style: muted),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
