import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/day_icon.dart';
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
import 'rest_timer.dart';
import 'session_logic.dart';

/// Training session, full screen:
/// start slider (first equipment, compound work first) → equipment (intro
/// animation, exercise options, inputs, swipe) → picker for the next free
/// equipment → treadmill → summary. A rest timer runs between sets.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key});

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

enum _Stage { start, picker, equipment, cardio, summary }

bool _finishedStatus(core.ChoiceStatus s) =>
    s == core.ChoiceStatus.done || s == core.ChoiceStatus.skipped;

class _SessionScreenState extends ConsumerState<SessionScreen> {
  String? _equipmentId;
  bool _cardioDone = false;
  bool _finished = false;

  /// Show every equipment instead of the start slider.
  bool _allEquipment = false;

  // Local overlays on Firestore, so the UI moves on at once even before the
  // local snapshot arrives.
  final _doneLocal = <String>{};
  final _undoneLocal = <String>{};
  final _skipLocal = <String, bool>{};
  final _swapLocal = <String, String?>{};

  String? get _uid => ref.read(uidProvider);
  String get _sessionId => ref.read(todaySessionIdProvider);

  // ------------------------------------------------------------- state ----

  Map<String, String> _swaps(SessionInfo? session) {
    final swaps = {...?session?.swaps};
    for (final e in _swapLocal.entries) {
      final to = e.value;
      to == null ? swaps.remove(e.key) : swaps[e.key] = to;
    }
    return swaps;
  }

  Set<String> _skipped(SessionInfo? session) {
    final skipped = {...?session?.skipped};
    for (final e in _skipLocal.entries) {
      e.value ? skipped.add(e.key) : skipped.remove(e.key);
    }
    return skipped;
  }

  Set<String> _done() => {
    ...ref.read(todayDoneCodesProvider),
    ..._doneLocal,
  }.difference(_undoneLocal);

  int _restFor(ProgramExercise target) =>
      (ref.read(userSettingsProvider).value ?? const UserSettings()).restFor(
        target.restSeconds,
      );

  // ----------------------------------------------------------- actions ----

  void _onLogged(StageExercise item, List<SetEntry> sets, int openAfter) {
    final uid = _uid;
    if (uid == null) return;
    final now = ref.read(clockProvider)();
    final code = item.exercise.code;
    ref
        .read(sessionRepositoryProvider)
        .logExercise(
          uid,
          sessionId: _sessionId,
          date: formatIsoDate(now),
          exerciseCode: code,
          sets: sets,
          now: now,
        );
    setState(() {
      _doneLocal.add(code);
      _undoneLocal.remove(code);
    });
    if (openAfter > 0) {
      ref
          .read(restTimerProvider.notifier)
          .start(_restFor(item.target), next: 'alat berikutnya');
    }
    _snack(
      '${item.exercise.name} tersimpan (${sets.length} set)',
      action: SnackBarAction(
        label: 'BATALKAN',
        onPressed: () =>
            _undo(item, [for (var i = 1; i <= sets.length; i++) i]),
      ),
    );
  }

  /// Deletes the logged sets of [item]; it can be done again.
  void _undo(StageExercise item, Iterable<int> setNumbers) {
    final uid = _uid;
    if (uid == null) return;
    final code = item.exercise.code;
    ref
        .read(sessionRepositoryProvider)
        .deleteExercise(
          uid,
          sessionId: _sessionId,
          exerciseCode: code,
          setNumbers: setNumbers,
        );
    ref.read(restTimerProvider.notifier).stop();
    HapticFeedback.mediumImpact();
    setState(() {
      _doneLocal.remove(code);
      _undoneLocal.add(code);
      _equipmentId = item.exercise.equipmentId;
    });
  }

  Future<void> _reopen(StageExercise item) async {
    final code = item.exercise.code;
    final logged = [
      for (final s in ref.read(todaySetsProvider))
        if (s.exerciseCode == code) s.setNumber,
    ];
    final ok = await _ask(
      title: 'Batalkan ${item.exercise.name}?',
      body:
          '${logged.isEmpty ? item.target.sets : logged.length} set yang '
          'tercatat hari ini dihapus, lalu gerakan ini bisa diulang.',
      yes: 'Batalkan catatan',
    );
    if (!ok) return;
    // Every possible set number, so nothing is left behind.
    final upTo = math.max(item.target.sets, logged.fold(0, math.max)) + 1;
    _undo(item, [for (var i = 1; i <= upTo; i++) i]);
  }

  void _setSkipped(List<String> codes, {required bool skipped}) {
    final uid = _uid;
    if (uid == null || codes.isEmpty) return;
    ref
        .read(sessionRepositoryProvider)
        .setSkipped(uid, _sessionId, codes, skipped: skipped);
    setState(() {
      for (final c in codes) {
        _skipLocal[c] = skipped;
      }
    });
  }

  void _skip(StageExercise item) {
    _setSkipped([item.exercise.code], skipped: true);
    _snack(
      '${item.exercise.name} dilewati',
      action: SnackBarAction(label: 'BATALKAN', onPressed: () => _unskip(item)),
    );
  }

  void _unskip(StageExercise item) {
    _setSkipped([item.exercise.code], skipped: false);
    setState(() => _equipmentId = item.exercise.equipmentId);
  }

  void _swap(StageExercise item, String? code) {
    final uid = _uid;
    if (uid == null) return;
    ref
        .read(sessionRepositoryProvider)
        .setSwap(uid, _sessionId, item.entry.programCode, code);
    setState(() => _swapLocal[item.entry.programCode] = code);
  }

  void _onSetDone(StageExercise item, int setNumber, int totalSets) {
    if (setNumber >= totalSets) return;
    ref
        .read(restTimerProvider.notifier)
        .start(
          _restFor(item.target),
          next: 'set ${setNumber + 1} ${item.exercise.name}',
        );
  }

  /// Skips every open exercise (owner, 2026-12-24: "lompat ke treadmill").
  Future<void> _jumpToCardio(List<String> open) async {
    final ok = await _ask(
      title: 'Langsung ke treadmill?',
      body:
          '${open.length} gerakan yang belum dikerjakan ditandai dilewati. '
          'Set yang sudah dicatat tetap tersimpan.',
      yes: 'Ke treadmill',
    );
    if (!ok) return;
    _setSkipped(open, skipped: true);
    ref.read(restTimerProvider.notifier).stop();
    setState(() => _equipmentId = null);
  }

  Future<void> _confirmFinish(List<String> open) async {
    final ok = await _ask(
      title: 'Selesaikan sesi?',
      body: open.isEmpty
          ? 'Sesi hari ini ditandai selesai.'
          : '${open.length} gerakan yang belum dicatat ditandai dilewati. '
                'Set yang sudah dicatat tetap tersimpan.',
      yes: 'Selesaikan',
    );
    if (!ok) return;
    _setSkipped(open, skipped: true);
    _finish();
  }

  void _finish() {
    final uid = _uid;
    if (uid != null && !_finished) {
      ref
          .read(sessionRepositoryProvider)
          .finishSession(uid, _sessionId, ref.read(clockProvider)());
    }
    ref.read(restTimerProvider.notifier).stop();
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

  Future<bool> _ask({
    required String title,
    required String body,
    required String yes,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Kembali'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  void _snack(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: action,
          duration: const Duration(seconds: 6),
          // With an action the snackbar would stay until tapped and cover
          // the bottom buttons.
          persist: false,
        ),
      );
  }

  // ------------------------------------------------------------- build ----

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(sessionDayProvider);
    final catalog = ref.watch(catalogProvider).value;
    final session = ref.watch(todaySessionProvider);
    ref.watch(todayDoneCodesProvider);

    if (day == null || catalog == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final plan = effectivePlan(day, _swaps(session));
    final done = _done();
    final skipped = _skipped(session);
    final choices = picker.sessionChoices(
      plan: planItems(plan, catalog),
      doneCodes: done.toList(),
      skippedCodes: skipped.toList(),
    );
    final open = [
      for (final e in choices.equipment)
        for (final x in e.exercises)
          if (!_finishedStatus(x.status)) x.exerciseCode,
    ];
    final allDone = open.isEmpty;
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
    final fresh = choices.equipment.every(
      (e) => e.exercises.every((x) => !_finishedStatus(x.status)),
    );

    final stage = _finished || (session?.isFinished ?? false)
        ? _Stage.summary
        : stay
        ? _Stage.equipment
        : allDone && day.treadmill != null && !_cardioDone
        ? _Stage.cardio
        : allDone
        ? _Stage.summary
        : fresh && !_allEquipment
        ? _Stage.start
        : _Stage.picker;

    if (stage == _Stage.summary &&
        !_finished &&
        !(session?.isFinished ?? false)) {
      // Every exercise is done and there is no treadmill step left.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_finished) _finish();
      });
    }

    StageExercise stageExercise(core.ExerciseChoice x) {
      final entry = plan.firstWhere((p) => p.code == x.exerciseCode);
      return StageExercise(
        exercise: catalog.exerciseByCode(x.exerciseCode)!,
        entry: entry,
        status: x.status,
        swapOptions: swapOptions(entry, plan, catalog),
      );
    }

    void showEquipment(core.EquipmentChoice choice) => _equipmentSheet(
      catalog.equipmentById(choice.equipmentId)!,
      [for (final x in choice.exercises) stageExercise(x)],
    );

    final Widget child = switch (stage) {
      _Stage.start => _StartSlider(
        key: const ValueKey('start'),
        day: day,
        catalog: catalog,
        choices: choices,
        onPick: (id) => setState(() => _equipmentId = id),
        onShowAll: () => setState(() => _allEquipment = true),
        onClose: _close,
      ),
      _Stage.picker => _Picker(
        key: const ValueKey('picker'),
        day: day,
        catalog: catalog,
        choices: choices,
        onPick: (id) => setState(() => _equipmentId = id),
        onFinishedTap: showEquipment,
        onClose: _close,
        onFinish: () => _confirmFinish(open),
        onCardio: day.treadmill == null ? null : () => _jumpToCardio(open),
      ),
      _Stage.equipment => ExerciseStage(
        key: ValueKey('equipment-${current!.equipmentId}'),
        equipment: catalog.equipmentById(current.equipmentId)!,
        exercises: [for (final x in current.exercises) stageExercise(x)],
        lockedHint: choices.hint,
        onLogged: (item, sets) => _onLogged(
          item,
          sets,
          open.where((c) => c != item.exercise.code).length,
        ),
        onSetDone: _onSetDone,
        onReopen: _reopen,
        onSkip: _skip,
        onUnskip: _unskip,
        onSwap: _swap,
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
                  sessionId: _sessionId,
                  date: _sessionId,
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
        onBack: _close,
      ),
      _Stage.summary => _Summary(
        key: const ValueKey('summary'),
        day: day,
        session: session,
        skipped: skipped.length,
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
          child: Column(
            children: [
              if (stage != _Stage.summary) const RestBanner(),
              Expanded(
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
            ],
          ),
        ),
      ),
    );
  }

  /// Done or skipped equipment: undo a logged exercise or bring a skipped one
  /// back.
  Future<void> _equipmentSheet(
    Equipment equipment,
    List<StageExercise> items,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceAlt,
      showDragHandle: true,
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: SvgPicture.asset(equipment.artAsset),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(equipment.name, style: text.titleLarge)),
                ],
              ),
              const SizedBox(height: 8),
              for (final item in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${item.exercise.code} · ${item.exercise.name}'),
                  subtitle: Text(switch (item.status) {
                    core.ChoiceStatus.done => 'Selesai',
                    core.ChoiceStatus.skipped => 'Dilewati',
                    core.ChoiceStatus.locked => 'Nanti',
                    _ => 'Belum dikerjakan',
                  }),
                  trailing: switch (item.status) {
                    core.ChoiceStatus.done => TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _reopen(item);
                      },
                      child: const Text('Batalkan'),
                    ),
                    core.ChoiceStatus.skipped => TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _unskip(item);
                      },
                      child: const Text('Kerjakan lagi'),
                    ),
                    _ => null,
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Header shared by the start slider and the picker: close, day title,
/// progress ring.
class _SessionHeader extends StatelessWidget {
  const _SessionHeader({
    required this.day,
    required this.choices,
    required this.onClose,
  });

  final ProgramDay day;
  final core.SessionChoices choices;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final total = choices.equipment.fold(0, (n, e) => n + e.exercises.length);
    final doneCount = choices.equipment.fold(
      0,
      (n, e) => n + e.exercises.where((x) => _finishedStatus(x.status)).length,
    );
    final kind = day.kind;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: onClose,
            tooltip: 'Tutup',
            icon: const Icon(Icons.close_rounded),
          ),
          if (kind != null) ...[
            DayIcon(kind: kind, size: 26),
            const SizedBox(width: 8),
          ],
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
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.hint);

  final String hint;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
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
                child: Text(hint, key: ValueKey(hint), style: text.bodyMedium),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// First equipment of the session as a card slider (owner, 2026-12-23): at
/// least 3 cards, the allowed ones first (compound opening, Rust
/// `start_equipment`), topped up with locked ones.
class _StartSlider extends StatefulWidget {
  const _StartSlider({
    super.key,
    required this.day,
    required this.catalog,
    required this.choices,
    required this.onPick,
    required this.onShowAll,
    required this.onClose,
  });

  final ProgramDay day;
  final Catalog catalog;
  final core.SessionChoices choices;
  final ValueChanged<String> onPick;
  final VoidCallback onShowAll;
  final VoidCallback onClose;

  @override
  State<_StartSlider> createState() => _StartSliderState();
}

class _StartSliderState extends State<_StartSlider> {
  final _pages = PageController(viewportFraction: 0.8);
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  List<core.EquipmentChoice> get _cards => [
    for (final id in widget.choices.startEquipment)
      ?widget.choices.equipment.where((e) => e.equipmentId == id).firstOrNull,
  ];

  void _pick(core.EquipmentChoice choice) {
    if (choice.status == core.ChoiceStatus.locked) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(widget.choices.hint)));
      return;
    }
    HapticFeedback.selectionClick();
    widget.onPick(choice.equipmentId);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cards = _cards;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final current = cards.isEmpty
        ? null
        : cards[_page.clamp(0, cards.length - 1)];
    final currentName = current == null
        ? ''
        : widget.catalog.equipmentById(current.equipmentId)?.name ?? '';
    final locked = current?.status == core.ChoiceStatus.locked;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SessionHeader(
          day: widget.day,
          choices: widget.choices,
          onClose: widget.onClose,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: _Hint(widget.choices.hint),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 2),
          child: Text('Mulai dari alat mana?', style: text.headlineSmall),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Geser kartu. Alat dipakai orang? Pilih opsi lain.',
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            itemCount: cards.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) => AnimatedBuilder(
              animation: _pages,
              builder: (context, child) {
                final page = _pages.hasClients && _pages.position.haveDimensions
                    ? _pages.page ?? 0
                    : 0.0;
                final t = (1 - (page - i).abs()).clamp(0.0, 1.0);
                return Transform.scale(scale: 0.9 + 0.1 * t, child: child);
              },
              child: FadeSlideIn(
                index: i,
                child: _StartCard(
                  choice: cards[i],
                  catalog: widget.catalog,
                  onTap: () => _pick(cards[i]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < cards.length; i++)
              AnimatedContainer(
                duration: Motion.normal,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _page
                      ? AppColors.primary
                      : AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: current == null || locked
                  ? null
                  : () => _pick(current),
              icon: const Icon(Icons.play_arrow_rounded, size: 26),
              label: Text(
                locked ? 'Kerjakan nanti' : 'Mulai di $currentName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8 + bottom),
          child: Center(
            child: TextButton(
              onPressed: widget.onShowAll,
              child: const Text('Lihat semua alat'),
            ),
          ),
        ),
      ],
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({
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
    final recommended = choice.status == core.ChoiceStatus.recommended;
    final locked = choice.status == core.ChoiceStatus.locked;
    final shown = locked
        ? choice.exercises
        : [
            for (final x in choice.exercises)
              if (x.status != core.ChoiceStatus.locked) x,
          ];

    return Pressable(
      onTap: onTap,
      semanticLabel: '${equipment.name}, ${_statusLabel(choice.status)}',
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: recommended ? AppColors.primary : AppColors.border,
            width: recommended ? 1.5 : 1,
          ),
          boxShadow: recommended
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.18),
                    blurRadius: 30,
                  ),
                ]
              : null,
        ),
        child: AnimatedOpacity(
          duration: Motion.normal,
          opacity: locked ? 0.5 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              switch (choice.status) {
                core.ChoiceStatus.recommended => const Tag.primary(
                  'MULAI DI SINI',
                  icon: Icons.star_rounded,
                ),
                core.ChoiceStatus.locked => const Tag(
                  'NANTI',
                  icon: Icons.lock_rounded,
                ),
                _ => const Tag('BISA JUGA', icon: Icons.check_rounded),
              },
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: SvgPicture.asset(equipment.artAsset)),
                ),
              ),
              Text(
                equipment.name,
                style: text.headlineSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              for (final x in shown.take(3))
                Text(
                  '${x.exerciseCode} · '
                  '${catalog.exerciseByCode(x.exerciseCode)?.name ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              if (locked)
                Text(
                  'Isolasi: setelah gerakan compound',
                  style: text.labelSmall?.copyWith(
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

String _statusLabel(core.ChoiceStatus status) => switch (status) {
  core.ChoiceStatus.recommended => 'direkomendasikan',
  core.ChoiceStatus.available => 'tersedia',
  core.ChoiceStatus.locked => 'terkunci',
  core.ChoiceStatus.done => 'selesai',
  core.ChoiceStatus.skipped => 'dilewati',
};

/// Choose the next equipment. The Rust core decides what is allowed.
class _Picker extends StatelessWidget {
  const _Picker({
    super.key,
    required this.day,
    required this.catalog,
    required this.choices,
    required this.onPick,
    required this.onFinishedTap,
    required this.onClose,
    required this.onFinish,
    required this.onCardio,
  });

  final ProgramDay day;
  final Catalog catalog;
  final core.SessionChoices choices;
  final ValueChanged<String> onPick;

  /// A done or skipped equipment was tapped.
  final ValueChanged<core.EquipmentChoice> onFinishedTap;
  final VoidCallback onClose;
  final VoidCallback onFinish;

  /// Jump straight to the treadmill; `null` without a treadmill step.
  final VoidCallback? onCardio;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SessionHeader(day: day, choices: choices, onClose: onClose),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: _Hint(choices.hint),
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
                    core.ChoiceStatus.done ||
                    core.ChoiceStatus.skipped => onFinishedTap(choice),
                    _ => onPick(choice.equipmentId),
                  },
                ),
              );
            },
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 12 + bottom),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onFinish,
                  child: const Text('Selesaikan'),
                ),
              ),
              if (onCardio != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: onCardio,
                    icon: const Icon(Icons.directions_walk_rounded),
                    label: const Text('Ke treadmill'),
                  ),
                ),
              ],
            ],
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
    final muted = status == core.ChoiceStatus.locked || _finishedStatus(status);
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
                  '${choice.exercises.where((x) => !_finishedStatus(x.status)).length} GERAKAN',
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Treadmill after the weights (spec 3), prefilled from the plan.
class _CardioStage extends StatefulWidget {
  const _CardioStage({
    super.key,
    required this.plan,
    required this.catalog,
    required this.onDone,
    required this.onSkip,
    required this.onBack,
  });

  final TreadmillPlan plan;
  final Catalog catalog;
  final void Function(int minutes, double? incline, double? speed) onDone;
  final VoidCallback onSkip;
  final VoidCallback onBack;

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
      onBack: widget.onBack,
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
    required this.skipped,
    required this.onClose,
  });

  final ProgramDay day;
  final SessionInfo? session;
  final int skipped;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final id = ref.watch(todaySessionIdProvider);
    final sets = ref.watch(todaySetsProvider);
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
          if (skipped > 0) ...[
            const SizedBox(height: 14),
            FadeSlideIn(
              index: 5,
              child: Text(
                '$skipped gerakan dilewati',
                style: text.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
          ],
          const Spacer(flex: 2),
          FadeSlideIn(
            index: 6,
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
