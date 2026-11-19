import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_tone.dart';
import '../forui/forui_overlays.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';
import 'app_button.dart';
import 'app_dialog_frame.dart';

class _DialogRouteScope extends InheritedWidget {
  const _DialogRouteScope({required this.animation, required super.child});

  final Animation<double> animation;

  static Animation<double>? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_DialogRouteScope>()
      ?.animation;

  @override
  bool updateShouldNotify(_DialogRouteScope old) => animation != old.animation;
}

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

  final String? message;
  final Widget? content;

  final IconData? icon;
  final AppTone tone;

  final List<Widget> actions;
  final double maxWidth;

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

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) {
  if (barrierColor != null) {
    return showGeneralDialog<T>(
      context: context,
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
    useRootNavigator: true,
    barrierDismissible: barrierDismissible,
    builder: (context, style, animation) => _DialogRouteScope(
      animation: animation,
      child: Builder(builder: builder),
    ),
  );
}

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
