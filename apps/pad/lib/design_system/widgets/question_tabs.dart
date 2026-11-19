import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_chip.dart';

class QuestionTab {
  const QuestionTab({
    required this.label,
    required this.selectedLabel,
    required this.semanticsLabel,
    this.done = false,
  });

  final String label;

  final String selectedLabel;

  final String semanticsLabel;

  final bool done;
}

class AppQuestionTabs extends StatefulWidget {
  const AppQuestionTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final List<QuestionTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<AppQuestionTabs> createState() => _AppQuestionTabsState();
}

class _AppQuestionTabsState extends State<AppQuestionTabs> {
  final _scroll = ScrollController();
  final _keys = <GlobalKey>[];

  @override
  void initState() {
    super.initState();
    _syncKeys();
    _revealSelected(animate: false);
  }

  @override
  void didUpdateWidget(AppQuestionTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncKeys();
    if (oldWidget.selected != widget.selected) {
      _revealSelected(animate: true);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _syncKeys() {
    while (_keys.length < widget.tabs.length) {
      _keys.add(GlobalKey());
    }
    if (_keys.length > widget.tabs.length) {
      _keys.removeRange(widget.tabs.length, _keys.length);
    }
  }

  void _revealSelected({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.selected >= _keys.length) return;
      final target = _keys[widget.selected].currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: animate ? context.motion(AppMotion.normal) : Duration.zero,
        curve: AppMotion.standard,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < widget.tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.s),
            KeyedSubtree(
              key: _keys[i],
              child: _Tab(
                tab: widget.tabs[i],
                selected: i == widget.selected,
                onPressed: () => widget.onSelected(i),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.tab,
    required this.selected,
    required this.onPressed,
  });

  final QuestionTab tab;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final tone = context.tone(AppTone.brand);
    final success = context.tone(AppTone.success);
    final Color fill;
    final Color foreground;
    if (selected) {
      fill = tone.container;
      foreground = tone.onContainer;
    } else if (tab.done) {
      fill = success.container;
      foreground = success.onContainer;
    } else {
      fill = scheme.surfaceContainerHigh;
      foreground = scheme.onSurfaceVariant;
    }

    final label = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (tab.done) ...[
          Icon(AppIcons.check, size: AppIconSizes.s, color: foreground),
          const SizedBox(width: AppSpacing.xs),
        ],
        Text(
          selected ? tab.selectedLabel : tab.label,
          maxLines: 1,
          style: context.textStyles.labelLarge?.copyWith(
            color: foreground,
            fontWeight: selected ? FontWeight.w700 : null,
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      selected: selected,
      label: tab.semanticsLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: AppTouchHeight(
        child: FTappable.static(
          onPress: onPressed,
          builder: (context, variants, _) => AnimatedContainer(
            duration: context.motion(AppMotion.fast),
            curve: AppMotion.standard,
            constraints: const BoxConstraints(
              minWidth: AppSizes.chipHeight,
              minHeight: AppSizes.chipHeight,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
            decoration: ShapeDecoration(
              color: variants.contains(FTappableVariant.pressed)
                  ? context.theme.colors.hover(fill)
                  : fill,
              shape: const StadiumBorder(),
            ),
            child: context.motion(AppMotion.fast) == Duration.zero
                ? label
                : AnimatedSize(
                    duration: context.motion(AppMotion.fast),
                    curve: AppMotion.standard,
                    child: label,
                  ),
          ),
        ),
      ),
    );
  }
}
