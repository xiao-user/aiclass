import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import 'ink_controller.dart';
import 'ink_models.dart';
import 'ink_reading.dart';
import 'ink_surface.dart';
import 'ink_tool_tray.dart';

class ScratchpadLayer extends ConsumerStatefulWidget {
  const ScratchpadLayer({
    super.key,
    required this.controller,
    required this.open,
    required this.onOpenChanged,
    required this.margin,
    required this.child,
    this.onRead,
    this.onAsk,
  });

  final InkController? controller;
  final bool open;
  final ValueChanged<bool> onOpenChanged;

  final EdgeInsets margin;

  final Widget child;

  final ValueChanged<InkReading>? onRead;

  final ValueChanged<List<InkStroke>>? onAsk;

  static const double _expandFrom = 0.4;

  @override
  ConsumerState<ScratchpadLayer> createState() => _ScratchpadLayerState();
}

class _ScratchpadLayerState extends ConsumerState<ScratchpadLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.open ? 1 : 0,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.enter,
    reverseCurve: AppMotion.exit,
  );

  CancelToken? _reading;

  @override
  void didUpdateWidget(ScratchpadLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.open ||
        oldWidget.controller != widget.controller ||
        widget.onRead == null) {
      _cancelReading();
    }
    if (oldWidget.open == widget.open) return;
    if (widget.open) {
      _controller.animateTo(1, duration: context.motion(AppMotion.normal));
    } else {
      _controller.animateBack(0, duration: context.motion(AppMotion.fast));
    }
  }

  void _cancelReading() {
    final reading = _reading;
    if (reading == null) return;
    _reading = null;
    reading.cancel();
  }

  @override
  void dispose() {
    _cancelReading();
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onOpenChanged(true);
  }

  Future<void> _read() async {
    final controller = widget.controller;
    if (controller == null || widget.onRead == null) return;
    if (_reading != null || controller.isEmpty) return;
    final reader = ref.read(inkReaderProvider);
    final cancel = _reading = CancelToken();
    setState(() {});
    InkReading? reading;
    Object? error;
    try {
      reading = await reader.read(controller.strokes, cancel);
    } on Object catch (e) {
      error = e;
    }
    if (!mounted || cancel.isCancelled || !identical(_reading, cancel)) return;
    setState(() => _reading = null);
    final l10n = context.l10n;
    if (error != null) {
      showAppToast(
        context,
        l10n.errorMessage(error),
        tone: AppTone.hint,
        icon: AppIcons.alert,
      );
      return;
    }
    if (reading == null) {
      showAppToast(
        context,
        l10n.inkReadUnreadable,
        tone: AppTone.hint,
        icon: AppIcons.alert,
      );
      return;
    }
    widget.onRead?.call(reading);
    widget.onOpenChanged(false);
  }

  void _ask() {
    final onAsk = widget.onAsk;
    final controller = widget.controller;
    if (onAsk == null || controller == null || controller.isEmpty) return;
    final strokes = controller.strokes;
    widget.onOpenChanged(false);
    onAsk(strokes);
  }

  Widget _toolRow(BuildContext context, InkController controller) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s),
      child: Row(
        children: [
          AppButton.text(
            label: l10n.commonCollapse,
            icon: AppIcons.expandMore,
            onPressed: () => widget.onOpenChanged(false),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Center(
                child: InkToolTray(
                  key: ObjectKey(controller),
                  controller: controller,
                  actions: [
                    if (widget.onRead != null)
                      InkTrayAction(
                        label: l10n.inkRead,
                        icon: AppIcons.scanDocument,
                        loading: _reading != null,
                        loadingLabel: l10n.inkReadBusy,
                        onPressed: _reading == null ? _read : null,
                      ),
                    if (widget.onAsk != null)
                      InkTrayAction(
                        label: l10n.inkAskNew,
                        icon: AppIcons.help,
                        onPressed: _reading == null ? _ask : null,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final open = widget.open && controller != null;
    final l10n = context.l10n;
    final margin = widget.margin;
    final panel = controller == null
        ? null
        : Semantics(
            container: true,
            explicitChildNodes: true,
            label: l10n.inkScratchpad,
            child: AppFloatingPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: InkSurface(
                      key: ObjectKey(controller),
                      controller: controller,
                      showPaper: false,
                      showGrid: false,
                    ),
                  ),
                  _toolRow(context, controller),
                ],
              ),
            ),
          );

    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            ignoring: open,
            child: ExcludeSemantics(excluding: open, child: widget.child),
          ),
        ),
        if (panel != null)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _curve,
              child: panel,
              builder: (context, panel) {
                final t = _curve.value;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (t < 1)
                      Positioned(
                        left: margin.left,
                        bottom: margin.bottom,
                        child: IgnorePointer(
                          ignoring: open,
                          child: ExcludeSemantics(
                            excluding: open,
                            child: Opacity(
                              opacity: 1 - t,
                              child: AppFab.quiet(
                                elevated: false,
                                icon: AppIcons.handwrite,
                                label: l10n.inkScratchpad,
                                onPressed: _open,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (t > 0)
                      Positioned.fill(
                        child: Padding(
                          padding: margin,
                          child: IgnorePointer(
                            ignoring: !open,
                            child: Opacity(
                              opacity: t,
                              child: Transform.scale(
                                scale:
                                    ScratchpadLayer._expandFrom +
                                    (1 - ScratchpadLayer._expandFrom) * t,
                                alignment: Alignment.bottomLeft,
                                child: panel,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}
