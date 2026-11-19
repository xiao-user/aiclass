import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/connectivity/connectivity.dart';
import '../../design_system/design_system.dart';
import '../../features/review/presentation/review_providers.dart';
import '../../l10n/l10n.dart';

class HubShell extends ConsumerStatefulWidget {
  const HubShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<HubShell> createState() => _HubShellState();
}

class _HubShellState extends ConsumerState<HubShell> {
  late final HubPagerController _pager = HubPagerController(
    widget.navigationShell.currentIndex.toDouble(),
  );

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _select(int index) => widget.navigationShell.goBranch(
    index,
    initialLocation: index == widget.navigationShell.currentIndex,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dueCount = ref.watch(todayReviewQueueProvider).length;
    return HubPagerScope(
      controller: _pager,
      child: HubScope(
        child: SafeArea(
          bottom: false,
          minimum: const EdgeInsets.only(top: AppSpacing.xl),
          child: Column(
            children: [
              const _OfflineBanner(),
              Expanded(child: widget.navigationShell),
              HubDock(
                destinations: [
                  HubDestination(
                    icon: AppIcons.learn,
                    iconAsset: HubAssets.home,
                    label: l10n.navLearn,
                    hue: HubHue.blue,
                  ),
                  HubDestination(
                    icon: AppIcons.practice,
                    iconAsset: HubAssets.practice,
                    label: l10n.navPractice,
                    hue: HubHue.blue,
                    badgeCount: dueCount,
                  ),
                  HubDestination(
                    icon: AppIcons.knowledge,
                    iconAsset: HubAssets.graph,
                    label: l10n.navGraph,
                    hue: HubHue.purple,
                  ),
                  HubDestination(
                    icon: AppIcons.mistakes,
                    iconAsset: HubAssets.mistakes,
                    label: l10n.navMistakes,
                    hue: HubHue.red,
                  ),
                  HubDestination(
                    icon: AppIcons.me,
                    iconAsset: HubAssets.me,
                    label: l10n.navMe,
                    hue: HubHue.mint,
                  ),
                ],
                selectedIndex: widget.navigationShell.currentIndex,
                onSelected: _select,
                position: _pager.position,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineBanner extends ConsumerWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(isOnlineProvider);
    return AnimatedSize(
      duration: context.motion(AppMotion.normal),
      curve: AppMotion.standard,
      child: online
          ? const SizedBox(width: double.infinity)
          : ColoredBox(
              color: context.tone(AppTone.hint).container,
              child: SafeArea(
                bottom: false,
                child: AppCallout.banner(
                  tone: AppTone.hint,
                  icon: AppIcons.offline,
                  message: context.l10n.offlineBanner,
                ),
              ),
            ),
    );
  }
}
