import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/connectivity/connectivity.dart';
import '../../design_system/design_system.dart';
import '../../features/review/presentation/review_providers.dart';
import '../../l10n/l10n.dart';
import '../router/app_routes.dart';

/// 主框架：按窗口宽度切换导航形态（docs/product/02-pad-experience.md 第 3 节）。
///
/// - medium 及以上：左侧导航栏，顶部是「拍题」大按钮；large 时展开文字标签
/// - compact：底部导航栏 + 右下角「拍题」悬浮按钮
class AdaptiveShell extends ConsumerWidget {
  const AdaptiveShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _select(int index) => navigationShell.goBranch(
    index,
    initialLocation: index == navigationShell.currentIndex,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final size = context.windowSize;
    final dueCount = ref.watch(todayReviewQueueProvider).length;

    final destinations = [
      AppNavDestination(
        icon: AppIcons.learn,
        selectedIcon: AppIcons.learn,
        label: l10n.navLearn,
      ),
      AppNavDestination(
        icon: AppIcons.practice,
        selectedIcon: AppIcons.practice,
        label: l10n.navPractice,
        badgeCount: dueCount,
      ),
      AppNavDestination(
        icon: AppIcons.knowledge,
        selectedIcon: AppIcons.knowledge,
        label: l10n.navGraph,
      ),
      AppNavDestination(
        icon: AppIcons.mistakes,
        selectedIcon: AppIcons.mistakes,
        label: l10n.navMistakes,
      ),
      AppNavDestination(
        icon: AppIcons.me,
        selectedIcon: AppIcons.me,
        label: l10n.navMe,
      ),
    ];

    void capture() => context.push(AppRoutes.capture);

    final body = Column(
      children: [
        const _OfflineBanner(),
        Expanded(child: navigationShell),
      ],
    );

    if (size.isCompact) {
      return AppScaffold(
        showHeader: false,
        body: Stack(
          children: [
            body,
            PositionedDirectional(
              end: AppSpacing.l,
              bottom: AppSpacing.l,
              child: AppFab.extended(
                icon: AppIcons.camera,
                label: l10n.navCapture,
                onPressed: capture,
              ),
            ),
          ],
        ),
        bottomBar: AppNavBar(
          destinations: destinations,
          selectedIndex: navigationShell.currentIndex,
          onSelected: _select,
        ),
      );
    }

    final extended = size.isLarge;
    return AppScaffold(
      showHeader: false,
      body: Row(
        children: [
          AppNavRail(
            extended: extended,
            destinations: destinations,
            selectedIndex: navigationShell.currentIndex,
            onSelected: _select,
            leading: extended
                ? AppFab.extended(
                    icon: AppIcons.camera,
                    label: l10n.navCapture,
                    onPressed: capture,
                    elevated: false,
                  )
                : AppFab.large(
                    icon: AppIcons.camera,
                    tooltip: l10n.navCapture,
                    onPressed: capture,
                  ),
          ),
          const AppDivider(vertical: true),
          Expanded(child: body),
        ],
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
          // 横幅的底色要铺到状态栏后面，所以外面再包一层同色底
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
