import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../tokens.dart';
import 'hub_layout.dart';

/// 枢纽页的顶带：左边是页面标题或一排文字页签，右边是状态胶囊、头像之类。
/// 没有标题栏和返回键（它是一级页）。高 72，不含顶部安全区。
class HubTopBar extends StatelessWidget {
  const HubTopBar({
    super.key,
    this.title,
    this.subtitle,
    this.tabs,
    this.leading,
    this.trailing = const [],
  }) : assert(title != null || tabs != null, '标题和页签至少要有一个');

  /// 页面标题。传了 [tabs] 时不显示标题（页签就是标题）。
  final String? title;
  final String? subtitle;

  /// 一排文字页签（`HubTabs`）。
  final Widget? tabs;

  /// 最左边的东西（头像）。
  final Widget? leading;

  /// 右边的东西，从左到右排。
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: subtitle == null
            ? AppSizes.hubTopBarHeight
            : context.scaled(AppSizes.hubTopBarHeight),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: HubInsets.of(context).horizontal,
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppSpacing.m),
              ],
              Expanded(
                child: tabs != null
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: tabs,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textStyles.headlineSmall?.copyWith(
                              color: HubPalette.onHub,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textStyles.bodyMedium?.copyWith(
                                color: HubPalette.onHubMuted,
                              ),
                            ),
                        ],
                      ),
              ),
              for (final item in trailing) ...[
                const SizedBox(width: AppSpacing.m),
                item,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 一个文字页签。
class HubTab<T> {
  const HubTab({required this.value, required this.label});

  final T value;
  final String label;
}

/// 文字页签：当前页是加粗的白字，下面一条短线；其余是 64% 白。每个页签触控 ≥ 48。
/// 切换时有 `tab` 的声音和触感。
class HubTabs<T> extends StatelessWidget {
  const HubTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onChanged,
  });

  final List<HubTab<T>> tabs;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.xl),
            _TabItem(
              label: tabs[i].label,
              selected: tabs[i].value == selected,
              onTap: () {
                if (tabs[i].value == selected) return;
                context.feedback.fire(FeedbackEvent.tab);
                onChanged(tabs[i].value);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FTappable.static(
      selected: selected,
      semanticsLabel: label,
      excludeSemantics: true,
      onPress: onTap,
      builder: (context, variants, _) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              style: context.textStyles.titleLarge?.copyWith(
                color: selected ? HubPalette.onHub : HubPalette.onHubMuted,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AnimatedContainer(
              duration: context.motion(AppMotion.fast),
              curve: AppMotion.standard,
              width: selected ? AppSizes.hubTabIndicatorWidth : 0,
              height: AppSizes.hubTabIndicatorHeight,
              decoration: const ShapeDecoration(
                gradient: LinearGradient(
                  colors: [HubPalette.actionTop, HubPalette.actionBottom],
                ),
                shape: StadiumBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
