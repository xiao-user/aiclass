import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/connectivity/connectivity.dart';
import '../../design_system/design_system.dart';
import '../../features/review/presentation/review_providers.dart';
import '../../l10n/l10n.dart';
import '../router/app_routes.dart';

/// 主框架：五个枢纽页共用的外壳（docs/product/06-hub-style.md）。
///
/// 深色的背景在最下面，上面是当前枢纽页（它自己画顶带和舞台），最底下是常驻的坞：
/// 五个目的地 + 左边的 AI 球（拍题）。所有窗口尺寸都是这一个形态。
/// 从功能块点进去的功能区都挂在根导航器上，会盖住整个外壳（包括坞）。
class HubShell extends ConsumerWidget {
  const HubShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _select(int index) => navigationShell.goBranch(
    index,
    initialLocation: index == navigationShell.currentIndex,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final dueCount = ref.watch(todayReviewQueueProvider).length;
    final online = ref.watch(isOnlineProvider);

    return HubScope(
      child: Column(
        children: [
          const _OfflineBanner(),
          Expanded(
            // 离线横幅已经占了状态栏的位置：枢纽页顶带不再让出第二次
            child: MediaQuery.removePadding(
              context: context,
              removeTop: !online,
              child: navigationShell,
            ),
          ),
          HubDock(
            destinations: [
              HubDestination(
                icon: AppIcons.learn,
                label: l10n.navLearn,
                hue: HubHue.indigo,
              ),
              HubDestination(
                icon: AppIcons.practice,
                label: l10n.navPractice,
                hue: HubHue.blue,
                badgeCount: dueCount,
              ),
              HubDestination(
                icon: AppIcons.knowledge,
                label: l10n.navGraph,
                hue: HubHue.violet,
              ),
              HubDestination(
                icon: AppIcons.mistakes,
                label: l10n.navMistakes,
                hue: HubHue.coral,
              ),
              HubDestination(
                icon: AppIcons.me,
                label: l10n.navMe,
                hue: HubHue.teal,
              ),
            ],
            selectedIndex: navigationShell.currentIndex,
            onSelected: _select,
            orbLabel: l10n.navCapture,
            onOrbPressed: () => context.push(AppRoutes.capture),
          ),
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
