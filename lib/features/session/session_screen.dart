import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/stepper.dart';
import '../../app/widgets/swipe_to_confirm.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/program.dart';
import '../../domain/session.dart';
import '../../src/rust/api/model.dart' as core;
import '../../src/rust/api/session.dart' as picker;
import 'equipment_intro.dart';
import 'exercise_stage.dart';
import 'session_logic.dart';

/// Training session, full screen:
/// picker (choose the next free equipment, compound work first) →
/// equipment (intro animation, exercise options, inputs, swipe) → back to the
/// picker → treadmill → summary.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key});

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

enum _Stage { picker, equipment, cardio, summary }

class _SessionScreenState extends ConsumerState<SessionScreen> {
  String? _equipmentId;
  bool _cardioDone = false;
  bool _finished = false;

  /// Logged in this screen; merged with Firestore so the UI moves on at once
  /// even before the local snapshot arrives.
  final _doneLocal = <String>{};

  String? get _uid => ref.read(uidProvider);

  void _onLogged(Exercise exercise, List<SetEntry> sets) {
    final uid = _uid;
    if (uid == null) return;
    final now = ref.read(clockProvider)();
    ref
        .read(sessionRepositoryProvider)
        .logExercise(
          uid,
          sessionId: ref.read(todaySessionIdProvider),
          date: formatIsoDate(now),
          exerciseCode: exercise.code,
          sets: sets,
          now: now,
        );
    setState(() => _doneLocal.add(exercise.code));
  }

  void _finish() {
    final uid = _uid;
    if (uid != null && !_finished) {
      ref
          .read(sessionRepositoryProvider)
          .finishSession(
            uid,
            ref.read(todaySessionIdProvider),
            ref.read(clockProvider)(),
          );
    }
    HapticFeedback.mediumImpact();
    setState(() => _finished = true);
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.today);
    }
  }

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(todayProgramProvider).value?.day;
    final catalog = ref.watch(catalogProvider).value;
    final session = ref.watch(todaySessionProvider);
    final done = {...ref.watch(todayDoneCodesProvider), ..._doneLocal};

    if (day == null || catalog == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final choices = picker.sessionChoices(
      plan: planItems(day, catalog),
      doneCodes: done.toList(),
      skippedCodes: const [],
    );
    final allDone = choices.equipment.every(
      (e) => e.status == core.ChoiceStatus.done,
    );
    final current = choices.equipment
        .where((e) => e.equipmentId == _equipmentId)
        .firstOrNull;
    // Leave the equipment once nothing on it can be done right now.
    final stay =
        current != null &&
        current.exercises.any(
          (x) =>
              x.status == core.ChoiceStatus.recommended ||
              x.status == core.ChoiceStatus.available,
        );

    final stage = _finished || (session?.isFinished ?? false)
        ? _Stage.summary
        : stay
        ? _Stage.equipment
        : allDone && day.treadmill != null && !_cardioDone
        ? _Stage.cardio
        : allDone
        ? _Stage.summary
        : _Stage.picker;

    if (stage == _Stage.summary &&
        !_finished &&
        !(session?.isFinished ?? false)) {
      // Every exercise is done and there is no treadmill step left.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_finished) _finish();
      });
    }

    final Widget child = switch (stage) {
      _Stage.picker => _Picker(
        key: const ValueKey('picker'),
        day: day,
        catalog: catalog,
        choices: choices,
        done: done,
        onPick: (id) => setState(() => _equipmentId = id),
        onClose: _close,
        onFinish: _confirmFinish,
      ),
      _Stage.equipment => ExerciseStage(
        key: ValueKey('equipment-${current!.equipmentId}'),
        equipment: catalog.equipmentById(current.equipmentId)!,
        exercises: [
          for (final x in current.exercises)
            StageExercise(
              exercise: catalog.exerciseByCode(x.exerciseCode)!,
              target: day.exercises.firstWhere(
                (e) => e.exerciseCode == x.exerciseCode,
              ),
              status: x.status,
            ),
        ],
        lockedHint: choices.hint,
        onLogged: _onLogged,
        onBack: () => setState(() => _equipmentId = null),
      ),
      _Stage.cardio => _CardioStage(
        key: const ValueKey('cardio'),
        plan: day.treadmill!,
        catalog: catalog,
        onDone: (minutes, incline, speed) {
          final uid = _uid;
          if (uid != null) {
            ref
                .read(sessionRepositoryProvider)
                .logCardio(
                  uid,
                  sessionId: ref.read(todaySessionIdProvider),
                  date: ref.read(todaySessionIdProvider),
                  exerciseCode: day.treadmill!.exerciseCode,
                  minutes: minutes,
                  incline: incline,
                  speedKmh: speed,
                );
          }
          _cardioDone = true;
          _finish();
        },
        onSkip: () {
          _cardioDone = true;
          _finish();
        },
        onBack: day.exercises.isEmpty ? _close : null,
      ),
      _Stage.summary => _Summary(
        key: const ValueKey('summary'),
        day: day,
        session: session,
        onClose: _close,
      ),
    };

    return PopScope(
      canPop: stage != _Stage.equipment,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _equipmentId = null);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: AnimatedSwitcher(
            duration: Motion.slow,
            switchInCurve: Motion.curve,
            switchOutCurve: Motion.curve,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(
                scale: Tween(begin: 0.98, end: 1.0).animate(a),
                child: child,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Future<void> _confirmFinish() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        title: const Text('Selesaikan sesi?'),
        content: const Text(
          'Gerakan yang belum dicatat akan dilewati. Set yang sudah dicatat tetap tersimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Lanjut latihan'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Selesaikan'),
          ),
        ],
      ),
    );
    if (ok ?? false) _finish();
  }
}

/// Choose the next equipment. The Rust core decides what is allowed.
class _Picker extends StatelessWidget {
  const _Picker({
    super.key,
    required this.day,
    required this.catalog,
    required this.choices,
    required this.done,
    required this.onPick,
    required this.onClose,
    required this.onFinish,
  });

  final ProgramDay day;
  final Catalog catalog;
  final core.SessionChoices choices;
  final Set<String> done;
  final ValueChanged<String> onPick;
  final VoidCallback onClose;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final total = choices.equipment.fold(0, (n, e) => n + e.exercises.length);
    final doneCount = choices.equipment.fold(
      0,
      (n, e) =>
          n +
          e.exercises.where((x) => x.status == core.ChoiceStatus.done).length,
    );
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
          child: Row(
            children: [
              IconButton(
                onPressed: onClose,
                tooltip: 'Tutup',
                icon: const Icon(Icons.close_rounded),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(day.title, style: text.titleLarge),
                    Text(
                      '$doneCount dari $total gerakan',
                      style: text.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              ProgressRing(
                value: total == 0 ? 0 : doneCount / total,
                size: 44,
                stroke: 5,
                child: Text(
                  '${total == 0 ? 0 : (doneCount * 100 / total).round()}%',
                  style: text.labelSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: FadeSlideIn(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: Motion.normal,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [...previous, ?current],
                      ),
                      child: Text(
                        choices.hint,
                        key: ValueKey(choices.hint),
                        style: text.bodyMedium,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Pilih alat', style: text.headlineSmall),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Alat dipakai orang? Pilih yang lain.',
                  style: text.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.82,
            ),
            itemCount: choices.equipment.length,
            itemBuilder: (context, i) {
              final choice = choices.equipment[i];
              return FadeSlideIn(
                index: i,
                child: _EquipmentCard(
                  choice: choice,
                  catalog: catalog,
                  onTap: () => switch (choice.status) {
                    core.ChoiceStatus.locked => _snack(context, choices.hint),
                    core.ChoiceStatus.done => _snack(
                      context,
                      'Semua gerakan di alat ini sudah selesai.',
                    ),
                    _ => onPick(choice.equipmentId),
                  },
                ),
              );
            },
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 12 + bottom),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onFinish,
              child: const Text('Selesaikan sesi'),
            ),
          ),
        ),
      ],
    );
  }

  static void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _EquipmentCard extends StatelessWidget {
  const _EquipmentCard({
    required this.choice,
    required this.catalog,
    required this.onTap,
  });

  final core.EquipmentChoice choice;
  final Catalog catalog;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final equipment = catalog.equipmentById(choice.equipmentId)!;
    final status = choice.status;
    final recommended = status == core.ChoiceStatus.recommended;
    final muted =
        status == core.ChoiceStatus.locked ||
        status == core.ChoiceStatus.done ||
        status == core.ChoiceStatus.skipped;
    final names = [
      for (final x in choice.exercises)
        catalog.exerciseByCode(x.exerciseCode)?.name ?? x.exerciseCode,
    ];

    return Pressable(
      onTap: onTap,
      semanticLabel: '${equipment.name}, ${_statusLabel(status)}',
      child: AnimatedContainer(
        duration: Motion.normal,
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(
            color: recommended ? AppColors.primary : AppColors.border,
            width: recommended ? 1.5 : 1,
          ),
          boxShadow: recommended
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    blurRadius: 24,
                  ),
                ]
              : null,
        ),
        padding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            AnimatedOpacity(
              duration: Motion.normal,
              opacity: muted ? 0.4 : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 26),
                  Expanded(
                    child: Center(child: SvgPicture.asset(equipment.artAsset)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    equipment.name,
                    style: text.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    names.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              child: switch (status) {
                core.ChoiceStatus.recommended => const Tag.primary(
                  'MULAI DI SINI',
                  icon: Icons.star_rounded,
                ),
                core.ChoiceStatus.locked => const Tag(
                  'NANTI',
                  icon: Icons.lock_rounded,
                ),
                core.ChoiceStatus.done => const Tag(
                  'SELESAI',
                  icon: Icons.check_rounded,
                ),
                core.ChoiceStatus.skipped => const Tag(
                  'DILEWATI',
                  icon: Icons.redo_rounded,
                ),
                core.ChoiceStatus.available => Tag(
                  '${choice.exercises.where((x) => x.status != core.ChoiceStatus.done).length} GERAKAN',
                ),
              },
            ),
          ],
        ),
      ),
    );
  }

  static String _statusLabel(core.ChoiceStatus status) => switch (status) {
    core.ChoiceStatus.recommended => 'direkomendasikan',
    core.ChoiceStatus.available => 'tersedia',
    core.ChoiceStatus.locked => 'terkunci',
    core.ChoiceStatus.done => 'selesai',
    core.ChoiceStatus.skipped => 'dilewati',
  };
}

/// Treadmill after the weights (spec 3), prefilled from the plan.
class _CardioStage extends StatefulWidget {
  const _CardioStage({
    super.key,
    required this.plan,
    required this.catalog,
    required this.onDone,
    required this.onSkip,
    this.onBack,
  });

  final TreadmillPlan plan;
  final Catalog catalog;
  final void Function(int minutes, double? incline, double? speed) onDone;
  final VoidCallback onSkip;
  final VoidCallback? onBack;

  @override
  State<_CardioStage> createState() => _CardioStageState();
}

class _CardioStageState extends State<_CardioStage> {
  late int _minutes = widget.plan.minutes;
  late double _incline = widget.plan.incline ?? 0;
  late double _speed = widget.plan.speedKmh ?? 3.5;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final exercise = widget.catalog.exerciseByCode(widget.plan.exerciseCode)!;
    final equipment = widget.catalog.equipmentById(exercise.equipmentId)!;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return EquipmentIntro(
      equipment: equipment,
      subtitle: 'Penutup: kardio',
      onBack: widget.onBack ?? widget.onSkip,
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  Expanded(child: SvgPicture.asset(exercise.illustrationAsset)),
                  Tag.primary(exercise.code),
                  const SizedBox(height: 6),
                  Text(exercise.name, style: text.headlineSmall),
                  Text(
                    exercise.note,
                    style: text.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 12 + bottom),
            decoration: const BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueStepper(
                  value: '$_minutes',
                  unit: 'menit',
                  semanticLabel: 'durasi',
                  onMinus: _minutes > 5
                      ? () => setState(() => _minutes -= 5)
                      : null,
                  onPlus: () => setState(() => _minutes += 5),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ValueStepper(
                        large: false,
                        value: formatNumber(_incline),
                        unit: 'incline',
                        semanticLabel: 'incline',
                        onMinus: _incline > 0
                            ? () => setState(() => _incline -= 0.5)
                            : null,
                        onPlus: () => setState(() => _incline += 0.5),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ValueStepper(
                        large: false,
                        value: formatNumber(_speed),
                        unit: 'km/jam',
                        semanticLabel: 'kecepatan',
                        onMinus: _speed > 0.5
                            ? () => setState(
                                () =>
                                    _speed = ((_speed - 0.1) * 10).round() / 10,
                              )
                            : null,
                        onPlus: () => setState(
                          () => _speed = ((_speed + 0.1) * 10).round() / 10,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SwipeToConfirm(
                  label: 'Geser untuk simpan treadmill',
                  onConfirmed: () => widget.onDone(_minutes, _incline, _speed),
                ),
                TextButton(
                  onPressed: widget.onSkip,
                  child: const Text('Lewati treadmill hari ini'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Summary extends ConsumerWidget {
  const _Summary({
    super.key,
    required this.day,
    required this.session,
    required this.onClose,
  });

  final ProgramDay day;
  final SessionInfo? session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final id = ref.watch(todaySessionIdProvider);
    final sets = (ref.watch(recentSetsProvider).value ?? const <LoggedSet>[])
        .where((s) => s.sessionId == id)
        .toList();
    final report = SessionReport(
      session ??
          SessionInfo(id: id, date: id, dayId: day.dayId, title: day.title),
      sets,
    );
    final start = session?.startedAt;
    final end = session?.finishedAt ?? ref.watch(clockProvider)();
    final minutes = start == null ? null : end.difference(start).inMinutes;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 16 + bottom),
      child: Column(
        children: [
          const Spacer(),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Motion.reduced(context)
                ? Duration.zero
                : const Duration(milliseconds: 700),
            curve: Curves.easeOutBack,
            builder: (context, v, child) =>
                Transform.scale(scale: v, child: child),
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.4),
                    blurRadius: 50,
                  ),
                ],
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 72,
                color: AppColors.onPrimary,
              ),
            ),
          ),
          const SizedBox(height: 28),
          FadeSlideIn(
            index: 2,
            child: Text('Latihan selesai!', style: text.displaySmall),
          ),
          const SizedBox(height: 6),
          FadeSlideIn(
            index: 3,
            child: Text(
              '${day.title} · ${formatDayMonth(parseIsoDate(id))}',
              style: text.bodyLarge?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 28),
          FadeSlideIn(
            index: 4,
            child: Row(
              children: [
                _SummaryStat(
                  value: '${report.exerciseCount}',
                  label: 'gerakan',
                ),
                _SummaryStat(value: '${report.setCount}', label: 'set'),
                _SummaryStat(
                  value: formatNumber(report.volumeKg.round()),
                  label: 'kg volume',
                ),
                if (minutes != null)
                  _SummaryStat(value: '$minutes', label: 'menit'),
              ],
            ),
          ),
          const Spacer(flex: 2),
          FadeSlideIn(
            index: 5,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onClose,
                child: const Text('Kembali ke beranda'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: text.headlineMedium?.copyWith(color: AppColors.primary),
          ),
          Text(
            label,
            style: text.labelMedium?.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
