import 'package:flutter/material.dart';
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

    Widget reviewIcon(IconData icon) => Badge(
      isLabelVisible: dueCount > 0,
      label: Text('$dueCount'),
      child: Icon(icon),
    );

    final destinations = [
      (
        const Icon(Icons.school_outlined),
        const Icon(Icons.school),
        l10n.navLearn,
      ),
      (
        const Icon(Icons.menu_book_outlined),
        const Icon(Icons.menu_book),
        l10n.navMistakes,
      ),
      (
        reviewIcon(Icons.event_repeat_outlined),
        reviewIcon(Icons.event_repeat),
        l10n.navReview,
      ),
      (const Icon(Icons.person_outline), const Icon(Icons.person), l10n.navMe),
    ];

    final body = Column(
      children: [
        const _OfflineBanner(),
        Expanded(child: navigationShell),
      ],
    );

    if (size.isCompact) {
      return Scaffold(
        body: body,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push(AppRoutes.capture),
          icon: const Icon(Icons.photo_camera_rounded),
          label: Text(l10n.navCapture),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _select,
          destinations: [
            for (final (icon, selected, label) in destinations)
              NavigationDestination(
                icon: icon,
                selectedIcon: selected,
                label: label,
              ),
          ],
        ),
      );
    }

    final extended = size.isLarge;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            minWidth: AppSizes.railWidth,
            labelType: extended
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: _select,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
              child: extended
                  ? FloatingActionButton.extended(
                      heroTag: 'capture',
                      elevation: 0,
                      onPressed: () => context.push(AppRoutes.capture),
                      icon: const Icon(Icons.photo_camera_rounded),
                      label: Text(l10n.navCapture),
                    )
                  : FloatingActionButton.large(
                      heroTag: 'capture',
                      elevation: 0,
                      tooltip: l10n.navCapture,
                      onPressed: () => context.push(AppRoutes.capture),
                      child: const Icon(Icons.photo_camera_rounded),
                    ),
            ),
            destinations: [
              for (final (icon, selected, label) in destinations)
                NavigationRailDestination(
                  icon: icon,
                  selectedIcon: selected,
                  label: Text(label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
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
                  icon: Icons.wifi_off_rounded,
                  message: context.l10n.offlineBanner,
                ),
              ),
            ),
    );
  }
}
