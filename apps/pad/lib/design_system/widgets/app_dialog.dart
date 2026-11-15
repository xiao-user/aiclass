import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_tone.dart';
import '../forui/forui_overlays.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';
import 'app_button.dart';
import 'app_dialog_frame.dart';

/// 路由弹窗把自己的进入 / 退出动画传给里面的 [AppDialogPanel]。
class _DialogRouteScope extends InheritedWidget {
  const _DialogRouteScope({required this.animation, required super.child});

  final Animation<double> animation;

  static Animation<double>? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_DialogRouteScope>()
      ?.animation;

  @override
  bool updateShouldNotify(_DialogRouteScope old) => animation != old.animation;
}

/// 弹窗的视觉：标题、可选图标、说明、内容、按钮行。
///
/// 路由弹窗用 [AppDialog]（经 [showAppDialog] 弹出）；不是路由的浮层
/// （如护眼提醒盖在整个 App 上）直接用这个，外观完全一致。
///
/// 进入时淡入并轻微放大（96% → 100%），[AppMotion.normal] + [AppMotion.enter]；
/// 路由弹窗跟着路由的动画走，独立使用时自己播一次入场动画。
class AppDialogPanel extends StatelessWidget {
  const AppDialogPanel({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.icon,
    this.tone = AppTone.brand,
    this.actions = const [],
    this.maxWidth = AppSizes.dialogNarrow,
    this.animation,
    this.header,
    this.illustration,
  });

  final String title;

  /// 说明文字。需要更复杂的内容时用 [content]。
  final String? message;
  final Widget? content;

  /// 顶部装饰槽内的语气图标，标题独立居中。
  final IconData? icon;
  final AppTone tone;

  /// 从左到右排列，最后一个是最重要的动作。
  final List<Widget> actions;
  final double maxWidth;

  /// 进入 / 退出动画。路由弹窗由 [AppDialog] 传入；为空时独立播一次入场动画。
  final Animation<double>? animation;
  final Widget? header;
  final Widget? illustration;

  @override
  Widget build(BuildContext context) {
    final animation = this.animation ?? _DialogRouteScope.maybeOf(context);
    if (animation != null) return _panel(context, animation);
    return _Entrance(builder: _panel);
  }

  Widget _panel(BuildContext context, Animation<double> animation) {
    final theme = Theme.of(context);
    final readings = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: theme.textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        if (message != null) ...[
          const SizedBox(height: AppSpacing.m),
          Text(
            message!,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
        if (content != null) ...[
          const SizedBox(height: AppSpacing.l),
          content!,
        ],
      ],
    );

    return FDialog(
      animation: animation,
      semanticsLabel: title,
      constraints: BoxConstraints(maxWidth: maxWidth),
      builder: (context, style) => AppDialogFrame(
        illustration: illustration,
        header:
            header ??
            (icon == null
                ? null
                : Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: context.tone(tone).container,
                        shape: AppShapes.control,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.l,
                          vertical: AppSpacing.s,
                        ),
                        child: Icon(
                          icon,
                          size: AppIconSizes.m,
                          color: context.tone(tone).onContainer,
                        ),
                      ),
                    ),
                  )),
        child: AppSurfaceScope(
          level: AppSurfaceLevel.block,
          child: _DialogBody(readings: readings, actions: actions),
        ),
      ),
    );
  }
}

/// 正文 + 按钮行。高度够时按钮固定在底部、只有正文滚动；不够时（极矮窗口、
/// 字号放大、iPad 横屏弹出软键盘）正文和按钮一起滚动。
///
/// 两种排法的树形状不同。正文挂同一个 [GlobalKey]，换排法时整块搬过去而不是重建：
/// 否则点输入框后键盘一升起、可用高度变小就换排法，输入框被重建、丢了焦点，
/// 键盘随即收回（2026-11-15 网关地址弹窗）。
class _DialogBody extends StatefulWidget {
  const _DialogBody({required this.readings, required this.actions});

  final Widget readings;
  final List<Widget> actions;

  @override
  State<_DialogBody> createState() => _DialogBodyState();
}

class _DialogBodyState extends State<_DialogBody> {
  final _readings = GlobalKey(debugLabel: 'app-dialog-readings');

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    final readings = KeyedSubtree(key: _readings, child: widget.readings);
    return LayoutBuilder(
      builder: (context, constraints) {
        final buttons = AppDialogActions(children: actions);
        if (constraints.maxHeight <
            context.scaled(AppSizes.buttonMedium + AppSpacing.xl) *
                (actions.length + 1)) {
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                readings,
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xl),
                  buttons,
                ],
              ],
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(child: SingleChildScrollView(child: readings)),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xl),
              buttons,
            ],
          ],
        );
      },
    );
  }
}

/// 不是路由的弹窗：自己带一个入场动画（路由弹窗用路由的）。
class _Entrance extends StatefulWidget {
  const _Entrance({required this.builder});

  final Widget Function(BuildContext context, Animation<double> animation)
  builder;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.normal,
    reverseDuration: AppMotion.fast,
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

/// 路由弹窗。用 [showAppDialog] 弹出，不要直接 `showDialog` / `showFDialog`。
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.icon,
    this.tone = AppTone.brand,
    this.actions = const [],
    this.maxWidth = AppSizes.dialogNarrow,
    this.header,
    this.illustration,
  });

  final String title;
  final String? message;
  final Widget? content;
  final IconData? icon;
  final AppTone tone;
  final List<Widget> actions;
  final double maxWidth;
  final Widget? header;
  final Widget? illustration;

  @override
  Widget build(BuildContext context) {
    return AppDialogPanel(
      title: title,
      message: message,
      content: content,
      icon: icon,
      tone: tone,
      actions: actions,
      maxWidth: maxWidth,
      header: header,
      illustration: illustration,
    );
  }
}

/// 弹出弹窗：统一的遮罩（来自主题）、进入 / 退出动画，并尊重"减少动态效果"。
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) {
  // 原生画布上的确认用真实颜色遮罩，避免 BackdropFilter 的合成范围受平台视图影响。
  if (barrierColor != null) {
    return showGeneralDialog<T>(
      context: context,
      // showGeneralDialog 默认挂根导航器，遮罩覆盖整个窗口。
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: barrierColor,
      transitionDuration: context.motion(AppMotion.normal),
      pageBuilder: (context, animation, secondaryAnimation) =>
          _DialogRouteScope(
            animation: animation,
            child: Builder(builder: builder),
          ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          child,
    );
  }
  return showFDialog<T>(
    context: context,
    // 和原来一样盖在整个 App 上（包括侧边导航栏），而不是只盖在当前分支的页面里
    useRootNavigator: true,
    barrierDismissible: barrierDismissible,
    builder: (context, style, animation) => _DialogRouteScope(
      animation: animation,
      child: Builder(builder: builder),
    ),
  );
}

/// 确认 / 取消一件事。点遮罩或取消都返回 false。
///
/// [destructive] 用于不可恢复的操作：确认按钮是红色实心，取消使用现有描边按钮。
/// 需要自己安排按钮（例如"继续 / 结束"这种没有明确取消含义的选择）时，
/// 改用 [showAppDialog] + [AppDialog]。
Future<bool> showAppConfirm({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? message,
  bool destructive = false,
  IconData? icon,
  Color? barrierColor,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    barrierColor: barrierColor,
    builder: (context) => AppDialog(
      title: title,
      message: message,
      icon: icon,
      tone: destructive ? AppTone.danger : AppTone.brand,
      actions: [
        AppButton.outline(
          label: cancelLabel,
          onPressed: () => Navigator.pop(context, false),
        ),
        if (destructive)
          AppButton.danger(
            label: confirmLabel,
            onPressed: () => Navigator.pop(context, true),
          )
        else
          AppButton.primary(
            label: confirmLabel,
            onPressed: () => Navigator.pop(context, true),
          ),
      ],
    ),
  );
  return result ?? false;
}

/// 底部面板（草稿纸等）：顶部大圆角、统一遮罩，可以向下拖动关闭。
///
/// [isScrollControlled] 为 true 时面板可以占满整个高度，否则最多占 9/16。
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool enableDrag = true,
  bool showDragHandle = false,
}) {
  return showFSheet<T>(
    context: context,
    useRootNavigator: true,
    side: FLayout.btt,
    draggable: enableDrag,
    mainAxisMaxRatio: isScrollControlled ? null : 9 / 16,
    builder: (context) => AppSheetSurface(
      showDragHandle: showDragHandle,
      child: Builder(builder: builder),
    ),
  );
}

/// 底部面板的底：顶部大圆角、比页面亮一档的底色（深色下越高越亮）。
class AppSheetSurface extends StatelessWidget {
  const AppSheetSurface({
    super.key,
    required this.child,
    this.showDragHandle = false,
  });

  final Widget child;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: AppForuiOverlays.surface(scheme),
        shape: AppShapes.sheet,
        shadows: AppForuiOverlays.shadow(scheme),
      ),
      child: ClipRSuperellipse(
        borderRadius: AppRadii.sheet,
        child: AppSurfaceScope(
          level: AppSurfaceLevel.block,
          child: showDragHandle
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: AppSpacing.m),
                    SizedBox(
                      width: AppSizes.minTouchTarget,
                      height: AppSpacing.xs,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: scheme.outline,
                          shape: AppShapes.pill,
                        ),
                      ),
                    ),
                    Flexible(child: child),
                  ],
                )
              : child,
        ),
      ),
    );
  }
}
