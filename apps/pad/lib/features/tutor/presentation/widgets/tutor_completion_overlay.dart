import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../tutor_controller.dart';

/// 从互动答题浮层直接复制：只替换结束内容，原互动答题实现保持独立。
class TutorCompletionOverlay extends ConsumerWidget {
  const TutorCompletionOverlay({
    super.key,
    required this.sessionId,
    required this.child,
    required this.completion,
    this.held = false,
  });
  final String? sessionId;
  final Widget child;
  final Widget completion;

  /// 草稿纸开着：作答面板先不出现，免得盖住学生正在写的画布，收纸后再出现。
  final bool held;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = sessionId;
    final vm = id == null ? null : ref.watch(tutorControllerProvider(id));
    final session = vm?.session;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final visible =
        vm != null &&
        !vm.responding &&
        session != null &&
        !session.abandoned &&
        session.outcome != null &&
        !keyboardOpen &&
        !held;
    final dockKey = ValueKey('$id/completion');
    final safe = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, bounds) => Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            left: AppSpacing.l + safe.left,
            right: AppSpacing.l + safe.right,
            bottom: AppSpacing.l + safe.bottom,
            child: IgnorePointer(
              ignoring: !visible,
              child: ExcludeSemantics(
                excluding: !visible,
                child: AnimatedSwitcher(
                  duration: keyboardOpen
                      ? Duration.zero
                      : context.motion(AppMotion.normal),
                  switchInCurve: AppMotion.enter,
                  switchOutCurve: AppMotion.exit,
                  layoutBuilder: (current, outgoing) => Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      for (final old in outgoing)
                        IgnorePointer(child: ExcludeSemantics(child: old)),
                      ?current,
                    ],
                  ),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, 1),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: !visible
                      ? const SizedBox.shrink()
                      : ConstrainedBox(
                          key: dockKey,
                          constraints: BoxConstraints(
                            maxHeight:
                                (bounds.maxHeight -
                                        safe.vertical -
                                        AppSpacing.l * 2)
                                    .clamp(0.0, bounds.maxHeight) *
                                AppSizes.tutorDockMaxShare,
                          ),
                          child: MediaQuery.removePadding(
                            context: context,
                            removeBottom: true,
                            removeLeft: true,
                            removeRight: true,
                            child: AppLightScope(
                              child: Builder(
                                builder: (context) => DefaultTextStyle(
                                  style: context.textStyles.bodyMedium!,
                                  child: AppTutorCompletionDock(
                                    resizeLabel:
                                        context.l10n.tutorCompleteResize,
                                    expandHint:
                                        context.l10n.tutorCompleteExpand,
                                    collapseHint:
                                        context.l10n.tutorCompleteCollapse,
                                    child: completion,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
