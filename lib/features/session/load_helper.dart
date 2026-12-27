import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../domain/format.dart';
import '../../src/rust/api/insights.dart' as insights;
import '../../src/rust/api/model.dart' as core;

/// Plates for each side (plate-loaded machines) and warm-up sets for the
/// chosen weight.
Future<void> showLoadHelper(
  BuildContext context, {
  required double workingKg,
  required core.LoadConfig load,
  required List<double> plates,
}) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: AppColors.surfaceAlt,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant);
    final warmups = insights.warmupSets(workingKg: workingKg, load: load);
    final plateLoaded = load.loadType == core.LoadType.plateLoaded;
    String side(double kg) {
      final p = insights.platesPerSide(totalKg: kg, plateSizesKg: plates);
      return p.perSideKg.isEmpty
          ? 'no plates'
          : '${p.perSideKg.map(formatNumber).join(' + ')} per side';
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (plateLoaded) ...[
              Text('${formatKg(workingKg)} in plates', style: text.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Both sides together, without the arm of the machine.',
                style: muted,
              ),
              const SizedBox(height: 16),
              PlateStack(
                insights.platesPerSide(
                  totalKg: workingKg,
                  plateSizesKg: plates,
                ),
              ),
              const SizedBox(height: 24),
            ],
            Text('Warm-up', style: text.titleLarge),
            const SizedBox(height: 4),
            Text(
              warmups.isEmpty
                  ? 'This weight is light enough to start right away.'
                  : 'Easy sets first, then your ${formatKg(workingKg)}. '
                        'They are not logged.',
              style: muted,
            ),
            const SizedBox(height: 8),
            for (final (i, w) in warmups.indexed)
              FadeSlideIn(
                index: i + 1,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: ProgressRing(
                    value: workingKg == 0 ? 0 : w.weightKg / workingKg,
                    size: 42,
                    stroke: 4,
                    child: Text('${i + 1}', style: text.labelLarge),
                  ),
                  title: Text('${formatKg(w.weightKg)} × ${w.reps}'),
                  subtitle: plateLoaded ? Text(side(w.weightKg)) : null,
                ),
              ),
          ],
        ),
      ),
    );
  },
);

/// The plates of one side on a bar, sliding on one after another.
class PlateStack extends StatelessWidget {
  const PlateStack(this.plates, {super.key});

  final core.PlateLoad plates;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final list = plates.perSideKg.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Per side: ${list.map(formatKg).join(', ')}',
          excludeSemantics: true,
          child: SizedBox(
            height: 124,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 12,
                  decoration: BoxDecoration(
                    color: const Color(0xFF8A9099),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      const SizedBox(width: 18),
                      for (final (i, kg) in list.indexed)
                        FadeSlideIn(
                          index: i * 2,
                          offset: const Offset(120, 0),
                          child: Container(
                            width: 34,
                            height: 62 + kg * 2.4,
                            margin: const EdgeInsets.only(right: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Color.lerp(
                                AppColors.chart[3],
                                AppColors.chart[0],
                                (kg / 25).clamp(0, 1),
                              ),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              formatNumber(kg),
                              style: text.labelLarge?.copyWith(
                                color: kg < 10
                                    ? AppColors.onSurface
                                    : AppColors.onPrimary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          list.isEmpty
              ? 'No plates needed.'
              : 'Each side: ${list.map(formatNumber).join(' + ')} kg',
          style: text.titleMedium,
        ),
        if (plates.missingKg > 0)
          Text(
            '${formatKg(plates.missingKg)} cannot be made with your plates.',
            style: text.bodySmall?.copyWith(color: RecoveryColors.recovering),
          ),
      ],
    );
  }
}
