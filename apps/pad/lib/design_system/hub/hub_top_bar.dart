import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../tokens.dart';
import 'hub_layout.dart';

class HubTopBar extends StatelessWidget {
  const HubTopBar({
    super.key,
    this.title,
    this.subtitle,
    this.tabs,
    this.leading,
    this.trailing = const [],
  }) : assert(title != null || tabs != null, '标题和页签至少要有一个');

  final String? title;
  final String? subtitle;

  final Widget? tabs;

  final Widget? leading;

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

class HubTab<T> {
  const HubTab({required this.value, required this.label});

  final T value;
  final String label;
}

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
