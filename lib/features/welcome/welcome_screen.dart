import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/exercise_motion.dart';

const _pages = [
  (
    code: '022',
    icon: Icons.waving_hand_rounded,
    chip: 'Good to see you',
    title: 'Welcome to\nGym-Tracker',
    body:
        'Your workout log for the gym floor. '
        'Sign in once, then it also works without internet.',
  ),
  (
    code: '064',
    icon: Icons.trending_up_rounded,
    chip: 'Next: 45 kg',
    title: 'Know what comes next',
    body:
        'Get a suggested workout, machine and weight for today. '
        'Machine taken? Pick any other one.',
  ),
  (
    code: '030',
    icon: Icons.timer_rounded,
    chip: 'Rest 1:30',
    title: 'Swipe, rest, repeat',
    body:
        'Save an exercise with one swipe. The rest timer starts by itself, '
        'and every new record gets its moment.',
  ),
];

/// Three pages for somebody who opens the app for the first time (owner,
/// 2026-12-28). Also in Settings, where it returns to Settings.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish() {
    // Fire and forget: the flag itself changes at once.
    ref.read(firstRunProvider).markWelcomeSeen();
    context.canPop() ? context.pop() : context.go(Routes.login);
  }

  void _goTo(int page) => Motion.reduced(context)
      ? _controller.jumpToPage(page)
      : _controller.animateToPage(
          page,
          duration: Motion.slow,
          curve: Motion.curve,
        );

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return PopScope(
      // Back goes one page back first.
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_page - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Visibility.maintain(
                    visible: !last,
                    child: TextButton(
                      onPressed: _finish,
                      child: const Text('Skip'),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (context, i) => AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => _Page(
                      index: i,
                      offset: Motion.reduced(context)
                          ? 0
                          : i -
                                (_controller.position.haveDimensions
                                    ? _controller.page!
                                    : _page.toDouble()),
                    ),
                  ),
                ),
              ),
              Semantics(
                label: 'Page ${_page + 1} of ${_pages.length}',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _pages.length; i++)
                      AnimatedContainer(
                        duration: Motion.normal,
                        curve: Motion.curve,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == _page ? 28 : 8,
                        height: 8,
                        decoration: ShapeDecoration(
                          shape: const StadiumBorder(),
                          color: i == _page
                              ? AppColors.primary
                              : AppColors.surfaceMuted,
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: FilledButton(
                  onPressed: last ? _finish : () => _goTo(_page + 1),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  child: Text(last ? 'Get started' : 'Next'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Page extends ConsumerWidget {
  const _Page({required this.index, required this.offset});

  final int index;

  /// Pages away from the middle: the parts slide at different speeds.
  final double offset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = _pages[index];
    final text = Theme.of(context).textTheme;
    final exercise = ref
        .watch(catalogProvider)
        .value
        ?.exerciseByCode(page.code);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ExcludeSemantics(
                child: SizedBox(
                  height: (box.maxHeight * 0.52).clamp(180, 380),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AspectRatio(
                        aspectRatio: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                AppColors.primary.withValues(alpha: 0.16),
                                AppColors.primary.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (exercise != null)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: ExerciseMotion(exercise),
                        ),
                      Align(
                        alignment: const Alignment(0.7, -0.85),
                        child: Transform.translate(
                          offset: Offset(offset * 160, 0),
                          child: _Tag(page.icon, page.chip),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Transform.translate(
                offset: Offset(offset * 60, 0),
                child: Text(
                  page.title,
                  style: text.displaySmall,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 12),
              Transform.translate(
                offset: Offset(offset * 110, 0),
                child: Text(
                  page.body,
                  style: text.bodyLarge?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: const ShapeDecoration(
      shape: StadiumBorder(side: BorderSide(color: AppColors.border)),
      color: AppColors.surfaceAlt,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Text(label, style: Theme.of(context).textTheme.labelLarge),
      ],
    ),
  );
}
