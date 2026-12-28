import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/rolling_number.dart';
import '../../data/nutrition_repository.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';

/// Protein and water of today: two tanks that fill up. Quick amounts in one
/// tap, any other amount (added or taken off) with the ± button.
class FuelCard extends ConsumerWidget {
  const FuelCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(todayNutritionProvider).value ?? const NutritionDay();
    final settings =
        ref.watch(userSettingsProvider).value ?? const UserSettings();
    // Negative amounts take off.
    void add({int protein = 0, int water = 0}) {
      if (protein == 0 && water == 0) return;
      final uid = ref.read(uidProvider);
      if (uid == null) return;
      final repo = ref.read(nutritionRepositoryProvider);
      final date = ref.read(todaySessionIdProvider);
      repo.add(uid, date, proteinG: protein, waterMl: water);
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '${protein != 0 ? '${protein.abs()} g protein' : '${formatNumber(water.abs())} ml water'} '
              '${protein + water > 0 ? 'added' : 'removed'}',
            ),
            persist: false,
            action: SnackBarAction(
              label: 'UNDO',
              onPressed: () =>
                  repo.add(uid, date, proteinG: -protein, waterMl: -water),
            ),
          ),
        );
    }

    return Row(
      children: [
        Expanded(
          child: _Tank(
            label: 'Protein',
            value: day.proteinG,
            goal: settings.proteinGoalG,
            unit: 'g',
            color: AppColors.primaryDim,
            steps: const [5, 20, 100],
            onAdd: (v) => add(protein: v),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Tank(
            label: 'Water',
            value: day.waterMl,
            goal: settings.waterGoalMl,
            unit: 'ml',
            color: const Color(0xFF4FA3E0),
            steps: const [200, 500, 1000],
            onAdd: (v) => add(water: v),
          ),
        ),
      ],
    );
  }
}

class _Tank extends StatefulWidget {
  const _Tank({
    required this.label,
    required this.value,
    required this.goal,
    required this.unit,
    required this.color,
    required this.steps,
    required this.onAdd,
  });

  final String label;
  final int value;
  final int goal;
  final String unit;
  final Color color;
  final List<int> steps;
  final ValueChanged<int> onAdd;

  @override
  State<_Tank> createState() => _TankState();
}

class _TankState extends State<_Tank> with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Motion.loops(context) ? _wave.repeat() : _wave.stop();
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  Future<void> _enter() async {
    final amount = await showDialog<int>(
      context: context,
      builder: (_) => _AmountDialog(
        label: widget.label,
        unit: widget.unit,
        current: widget.value,
      ),
    );
    if (amount != null) widget.onAdd(amount);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final level = widget.goal <= 0 ? 0.0 : widget.value / widget.goal;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: level.clamp(0, 1)),
        duration: Motion.reduced(context)
            ? Duration.zero
            : const Duration(milliseconds: 900),
        curve: Curves.easeOutBack,
        builder: (context, v, child) => CustomPaint(
          painter: WavePainter(level: v, time: _wave, color: widget.color),
          child: child,
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(widget.label, style: text.titleMedium)),
                  if (level >= 1)
                    const Icon(Icons.check_circle_rounded, size: 18),
                  const SizedBox(width: 6),
                  Pressable(
                    onTap: _enter,
                    semanticLabel: 'Enter ${widget.label.toLowerCase()} amount',
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.primary,
                      ),
                      alignment: Alignment.center,
                      child: ExcludeSemantics(
                        child: Text(
                          '±',
                          textScaler: TextScaler.noScaling,
                          style: text.headlineSmall?.copyWith(
                            color: AppColors.onPrimary,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              FittedBox(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    RollingNumber(
                      formatNumber(widget.value),
                      style: text.headlineMedium,
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 5, bottom: 4),
                      child: Text(
                        'of ${formatNumber(widget.goal)} ${widget.unit}',
                        style: text.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (i, s) in widget.steps.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Pressable(
                        onTap: () => widget.onAdd(s),
                        semanticLabel:
                            'Add $s ${widget.unit} ${widget.label.toLowerCase()}',
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('+$s', style: text.labelLarge),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Type an amount, then add it or take it off. Returns the signed change.
class _AmountDialog extends StatefulWidget {
  const _AmountDialog({
    required this.label,
    required this.unit,
    required this.current,
  });

  final String label;
  final String unit;
  final int current;

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _amount => int.tryParse(_controller.text) ?? 0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final amount = _amount;
    // Never below zero.
    final less = math.min(amount, widget.current);
    String total(int v) => '${formatNumber(v)} ${widget.unit}';
    return AlertDialog(
      backgroundColor: AppColors.surfaceAlt,
      title: Text('${widget.label} today'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Now ${total(widget.current)}',
            style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            style: text.headlineSmall,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            decoration: InputDecoration(hintText: '0', suffixText: widget.unit),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_amount > 0) Navigator.pop(context, _amount);
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _button(
                  icon: Icons.remove_rounded,
                  label: 'Subtract',
                  result: amount > 0 ? total(widget.current - less) : null,
                  onPressed: less > 0
                      ? () => Navigator.pop(context, -less)
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _button(
                  icon: Icons.add_rounded,
                  label: 'Add',
                  result: amount > 0 ? total(widget.current + amount) : null,
                  primary: true,
                  onPressed: amount > 0
                      ? () => Navigator.pop(context, amount)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// A button with the new total under it.
  Widget _button({
    required IconData icon,
    required String label,
    required String? result,
    required VoidCallback? onPressed,
    bool primary = false,
  }) {
    final child = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        children: [Icon(icon, size: 20), const SizedBox(width: 6), Text(label)],
      ),
    );
    final style = FilledButton.styleFrom(
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      backgroundColor: primary ? null : AppColors.surfaceMuted,
      foregroundColor: primary ? null : AppColors.onSurface,
    );
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: onPressed, style: style, child: child),
        ),
        const SizedBox(height: 6),
        Text(
          result == null ? '' : '= $result',
          maxLines: 1,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: AppColors.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// Liquid that fills a box to [level] (0..1), with two slow waves on top.
class WavePainter extends CustomPainter {
  WavePainter({
    required this.level,
    required this.time,
    required this.color,
    this.strength = 1,
  }) : super(repaint: time);

  final double level;
  final Animation<double> time;
  final Color color;

  /// Opacity factor.
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    if (level <= 0) return;
    final amp = level >= 1 ? 0.0 : math.min(6.0, size.height * 0.03);
    for (final (phase, alpha) in const [(0.0, 0.18), (0.45, 0.26)]) {
      final path = Path()..moveTo(0, size.height);
      final top = size.height * (1 - level);
      for (var x = 0.0; x <= size.width + 6; x += 6) {
        path.lineTo(
          x,
          top +
              amp *
                  math.sin(
                    2 * math.pi * (x / size.width * 1.3 + phase + time.value),
                  ),
        );
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: alpha * strength),
      );
    }
  }

  @override
  bool shouldRepaint(WavePainter old) =>
      old.level != level || old.color != color || old.strength != strength;
}
