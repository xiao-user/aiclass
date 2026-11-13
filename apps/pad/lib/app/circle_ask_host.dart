import 'dart:async';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/error/app_exception.dart';
import '../core/utils/ids.dart';
import '../design_system/design_system.dart';
import '../features/ask/ask.dart';
import '../features/mistakes/mistakes.dart';
import '../features/practice/practice.dart' hide NextStepBlock;
import '../features/tutor/domain/tutor_block.dart';
import '../features/tutor/tutor.dart';
import '../l10n/l10n.dart';
import '../shared/circle/circle_capture.dart';
import '../shared/circle/circle_floating_layout.dart';
import '../shared/circle/circle_floating_surface.dart';
import '../shared/circle/circle_math.dart';
import '../shared/circle/circle_selection.dart';
import '../shared/circle/circle_selection_glow.dart';
import '../shared/circle/circle_source.dart';
import '../shared/data/skill_catalog.dart';
import '../shared/history/conversation_store.dart';
import 'router/app_routes.dart';
import 'router/root_modal_observer.dart';

/// 全局入口与冻结画面。圈选在独立层中完成，不把笔画交给原页面。
class CircleAskHost extends ConsumerStatefulWidget {
  const CircleAskHost({super.key, required this.router, required this.child});
  final GoRouter router;
  final Widget child;
  @override
  ConsumerState<CircleAskHost> createState() => _CircleAskHostState();
}

class _CircleAskHostState extends ConsumerState<CircleAskHost>
    with WidgetsBindingObserver {
  final _boundary = GlobalKey();
  final _registry = CircleRegistry();
  final _focus = FocusNode();
  late final CircleDismiss _dismiss;
  ui.Image? _image;
  Size? _viewport;
  List<CircleRegion> _regions = [];
  final List<Offset> _points = [];
  int? _pointer;
  PointerDeviceKind? _pointerKind;
  int _generation = 0;
  CancelToken? _cancel;
  bool _capturing = false, _reading = false;
  String? _message;
  Uint8List? _crop;
  AskSelection? _selection;
  String? _sessionId;
  String _route = '';
  ValueKey<String>? _page;
  VoidCallback? _onHelpReceived;
  CircleSelection? _lasso;
  bool _panelReady = false, _panelVisible = false;
  Offset _panelOffset = Offset.zero;
  Map<String, dynamic> _archiveOrigin = {};

  bool get _active => _capturing || _image != null;
  String get _path => widget.router.routerDelegate.currentConfiguration.isEmpty
      ? ''
      : widget.router.routerDelegate.currentConfiguration.last.matchedLocation;
  ValueKey<String>? get _pageKey =>
      widget.router.routerDelegate.currentConfiguration.isEmpty
      ? null
      : widget.router.routerDelegate.currentConfiguration.last.pageKey;
  bool get _allowed =>
      _path.isNotEmpty &&
      !_path.startsWith('/me/') &&
      // 板书页有当前行求助；播放时不把全局圈选按钮压在解析纸面上。
      !_path.startsWith('/home/explain/') &&
      // 单题详情已有解析面板，保持其关闭与翻题热区无遮挡。
      !(_path.startsWith('${AppRoutes.mistakes}/') &&
          _path != AppRoutes.mistakeList &&
          _path != AppRoutes.mistakeSubjects) &&
      _path != AppRoutes.onboarding &&
      _path != AppRoutes.capture &&
      // 课堂上 AI 全关（docs/product/features/classroom.md「规则」）
      _path != AppRoutes.classroom;

  @override
  void initState() {
    super.initState();
    _dismiss = ref.read(circleDismissProvider);
    WidgetsBinding.instance.addObserver(this);
    _route = _path;
    _page = _pageKey;
    widget.router.routerDelegate.addListener(_routeChanged);
  }

  void _routeChanged() {
    if (_path == _route && _pageKey == _page) return;
    _route = _path;
    _page = _pageKey;
    // Router 可能在构建 Navigator 时通知；立即让旧回调失效，帧后再更新界面。
    final generation = ++_generation;
    _cancel?.cancel();
    _dismiss.close = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) _close();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _current(int generation) =>
      mounted &&
      generation == _generation &&
      _page == _pageKey &&
      _route == _path &&
      _allowed &&
      ref.read(circleCaptureAvailableProvider).value == true;

  bool _ownersPresent(Iterable<CircleRegion> regions) {
    final ids = _registry.snapshot().map((r) => r.content.id).toSet();
    return regions.every((r) => ids.contains(r.content.id));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _close();
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_routeChanged);
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _cancel?.cancel();
    _dismiss.close = null;
    _image?.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _close() {
    if (!mounted) return;
    _generation++;
    _cancel?.cancel();
    _dismiss.close = null;
    final old = _image;
    setState(() {
      _image = null;
      _viewport = null;
      _crop = null;
      _selection = null;
      _sessionId = null;
      _archiveOrigin = {};
      _onHelpReceived = null;
      _lasso = null;
      _panelReady = _panelVisible = false;
      _panelOffset = Offset.zero;
      _capturing = false;
      _reading = false;
      _message = null;
      _points.clear();
      _pointer = null;
    });
    // RawImage may still be in the frame being replaced.
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  Future<void> _begin() async {
    if (_active ||
        !_allowed ||
        ref.read(circleCaptureAvailableProvider).value != true) {
      return;
    }
    _route = _path;
    _page = _pageKey;
    FocusManager.instance.primaryFocus?.unfocus();
    final generation = ++_generation;
    setState(() {
      _capturing = true;
      _message = null;
    });
    _dismiss.close = _close;
    _focus.requestFocus();
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!_current(generation)) return;
      final boundary =
          _boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final viewport = boundary.size;
      final regions = _registry.snapshot();
      var expired = false;
      final capture = ref.read(circleSnapshotProvider)(boundary);
      // timeout 不会取消平台截图；晚到的图像也需要释放。
      unawaited(
        capture.then((image) {
          if (expired) image.dispose();
        }, onError: (Object _, StackTrace _) {}),
      );
      final image = await capture.timeout(
        const Duration(seconds: 4),
        onTimeout: () {
          expired = true;
          throw TimeoutException('window capture timed out');
        },
      );
      if (!_current(generation)) {
        image.dispose();
        return;
      }
      final idsBefore = regions
          .map((r) => (r.content.id, r.content.text, r.rect))
          .toSet();
      final idsAfter = _registry
          .snapshot()
          .map((r) => (r.content.id, r.content.text, r.rect))
          .toSet();
      if (boundary.size != viewport ||
          idsBefore.length != idsAfter.length ||
          !idsBefore.containsAll(idsAfter)) {
        image.dispose();
        throw StateError('learning content changed while capturing');
      }
      setState(() {
        _capturing = false;
        _image = image;
        _viewport = viewport;
        _regions = regions;
      });
    } on Object {
      if (!mounted || generation != _generation) return;
      setState(() {
        _capturing = false;
        _message = context.l10n.circleCaptureFailed;
      });
      _dismiss.close = null;
    }
  }

  void _down(PointerDownEvent e) {
    if (_lasso != null ||
        _reading ||
        _selection != null ||
        e.kind == PointerDeviceKind.invertedStylus) {
      return;
    }
    // 笔优先：手掌或手指先落下并一直按着，笔落下就接管它的笔画（它之后的移动、抬起、取消都不再认）；
    // 笔已经在画时，后来的触摸一律忽略。
    if (_pointer != null &&
        (e.kind != PointerDeviceKind.stylus ||
            _pointerKind == PointerDeviceKind.stylus)) {
      return;
    }
    _pointer = e.pointer;
    _pointerKind = e.kind;
    setState(() {
      _points
        ..clear()
        ..add(e.localPosition);
      _message = null;
    });
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    setState(() => _points.add(e.localPosition));
  }

  void _cancelStroke(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    setState(() {
      _pointer = null;
      _points.clear();
    });
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _points.add(e.localPosition);
    final selected = CircleSelection.from(_points, _viewport!);
    if (selected == null) {
      setState(() {
        _points.clear();
        _message = context.l10n.circleInvalid;
      });
      return;
    }
    unawaited(_read(selected));
  }

  void _reselect() {
    _generation++;
    _cancel?.cancel();
    setState(() {
      _reading = false;
      _selection = null;
      _sessionId = null;
      _onHelpReceived = null;
      _lasso = null;
      _panelReady = _panelVisible = false;
      _panelOffset = Offset.zero;
      _message = null;
      _points.clear();
      _crop = null;
    });
  }

  Future<void> _read(CircleSelection selected) async {
    if (!_current(_generation)) {
      _close();
      return;
    }
    final generation = ++_generation;
    final reader = ref.read(selectionReaderProvider);
    final cancel = _cancel = CancelToken();
    setState(() {
      _reading = true;
      _message = null;
      _lasso = selected;
      _panelReady = _panelVisible = false;
      _panelOffset = Offset.zero;
    });
    final hit = _regions.where((r) => selected.overlaps(r.rect)).toList()
      ..sort(
        (a, b) => (a.rect.width * a.rect.height).compareTo(
          b.rect.width * b.rect.height,
        ),
      );
    final centered = hit
        .where((r) => r.rect.contains(selected.bounds.center))
        .toList();
    final candidates = centered.isEmpty ? hit : centered;
    final anchor = candidates.firstOrNull;
    // 多个无父子关系的题目争用焦点时，不猜题目或讲题会话，交给独立答疑澄清。
    final focus =
        anchor != null &&
            candidates.every(
              (r) => r == anchor || anchor.ancestorIds.contains(r.content.id),
            )
        ? anchor
        : null;
    // 只沿同一个注册的内容祖先链补背景，不合并相邻或重叠的另一题。
    final family = hit.where(
      (r) => r == focus || (focus?.ancestorIds.contains(r.content.id) ?? false),
    );
    final background = family
        .map((r) => r.content.text)
        .where((s) => s.isNotEmpty)
        .toSet()
        .join('\n');
    final continuation = family
        .where(
          (r) =>
              r.content.onAsk != null &&
              r.rect.contains(selected.bounds.center),
        )
        .firstOrNull;
    try {
      final crop = await CircleCapture.crop(_image!, selected, _viewport!);
      if (!_current(generation)) return;
      setState(() => _crop = crop);
      final text = await reader.read(crop, _route, cancel);
      if (!_current(generation)) return;
      if (!_ownersPresent(family)) {
        _close();
        return;
      }
      if (text == null || text.trim().isEmpty) {
        setState(() {
          _reading = false;
          _message = context.l10n.circleUnreadable;
        });
        return;
      }
      if (continuation != null) {
        final handled = await continuation.content.onAsk!(text);
        if (!_current(generation)) return;
        if (handled) {
          _close();
          return;
        }
      }
      final sessionId = newId();
      final archive = ref.read(conversationStoreProvider);
      final imagePath = await archive.saveImage(sessionId, crop);
      if (!_current(generation)) {
        await archive.discardImage(imagePath);
        return;
      }
      setState(() {
        _reading = false;
        _sessionId = sessionId;
        _archiveOrigin = {
          'imagePath': imagePath,
          'route': _route,
          if (focus != null) 'contentId': focus.content.id,
        };
        final callbacks = family
            .map((r) => r.content.onHelpReceived)
            .whereType<VoidCallback>()
            .toList();
        _onHelpReceived = () {
          if (!_current(generation)) return;
          for (final callback in callbacks) {
            callback();
          }
        };
        _selection = AskSelection(
          text: text,
          contextText: background.length > 6000
              ? background.substring(0, 6000)
              : background,
          source: _route,
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _reading = false;
        _message = context.l10n.errorMessage(AppException.from(error));
      });
    }
  }

  Future<void> _nextStep(NextStepBlock block) async {
    final parentId = _sessionId;
    final archive = ref.read(conversationStoreProvider);
    final router = widget.router;
    final store = ref.read(tutorSessionRepositoryProvider);
    final catalogFuture = ref.read(skillCatalogProvider.future);
    final pageContext =
        router.routerDelegate.navigatorKey.currentState?.overlay?.context;
    _close();
    try {
      switch (block.action) {
        case NextStepAction.practiceKp:
          if (block.knowledgePointId == null || pageContext == null) return;
          final catalog = await catalogFuture;
          if (!mounted || !pageContext.mounted) return;
          final skill = catalog.byId(block.skillId ?? '');
          if (skill == null) {
            await startKpPractice(pageContext, ref, block.knowledgePointId!);
          } else {
            await startSkillPractice(pageContext, ref, skill);
          }
        case NextStepAction.openMistakes:
          if (block.knowledgePointId != null && pageContext != null) {
            openMistakesFor(pageContext, ref, block.knowledgePointId!);
          }
        case NextStepAction.startTutor:
          final problem = block.problem;
          if (problem == null) return;
          final session = await store.create(problem);
          if (parentId != null) await archive.link(parentId, session.id);
          if (mounted) unawaited(router.push(AppRoutes.tutor(session.id)));
        case NextStepAction.capture:
          unawaited(router.push(AppRoutes.capture));
        case NextStepAction.unknown:
          break;
      }
    } on Object catch (error) {
      if (mounted) setState(() => _message = context.l10n.errorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final modalVisible = ref.watch(rootModalProvider);
    final captureAvailable =
        ref.watch(circleCaptureAvailableProvider).value == true;
    final l10n = context.l10n;
    final currentSize = MediaQuery.sizeOf(context);
    if (_viewport != null && _viewport != currentSize) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _active) _close();
      });
    }
    final image = _image;
    final lasso = _lasso;
    final thinking = lasso != null && _message == null && !_panelReady;
    final layout = lasso == null ? null : _layout(context);
    return Focus(
      focusNode: _focus,
      onKeyEvent: (node, event) {
        if (_active &&
            event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          _close();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: CircleRegistryScope(
        registry: _registry,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              excluding: image != null,
              child: ExcludeFocus(
                excluding: _active,
                child: IgnorePointer(
                  ignoring: _active,
                  child: RepaintBoundary(key: _boundary, child: widget.child),
                ),
              ),
            ),
            if (image == null &&
                !_capturing &&
                _allowed &&
                captureAvailable &&
                MediaQuery.viewInsetsOf(context).bottom == 0 &&
                !modalVisible)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.s),
                  child: AppIconButton(
                    key: const ValueKey('circle-ask-entry'),
                    icon: AppIcons.crop,
                    tooltip: l10n.circleAskTitle,
                    kind: AppIconButtonKind.tonal,
                    onPressed: _begin,
                  ),
                ),
              ),
            if (image != null) ...[
              Positioned.fill(
                child: RawImage(image: image, fit: BoxFit.fill),
              ),
              if (lasso != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: context.colors.scrim.withValues(alpha: .08),
                    ),
                  ),
                ),
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _cancelStroke,
                  child: CustomPaint(
                    painter: _CirclePainter(
                      List.of(_points),
                      context.colors.primary,
                    ),
                  ),
                ),
              ),
              if (thinking)
                Positioned.fill(child: CircleSelectionGlow(selection: lasso)),
              if (lasso == null)
                Positioned(
                  top: MediaQuery.paddingOf(context).top + AppSpacing.m,
                  left: AppSpacing.l,
                  right: AppSpacing.l,
                  child: _toolbar(context),
                ),
              if (layout != null)
                CircleFloatingSurface(
                  capsuleRect: layout.capsule,
                  panelRect: layout.panel,
                  expanded: _panelReady || _message != null,
                  capsule: _capsule(context),
                  panel: _selection != null
                      ? _panel(context)
                      : _readingError(context),
                  onExpanded: () {
                    if (mounted && _panelReady && !_panelVisible) {
                      setState(() => _panelVisible = true);
                    }
                  },
                ),
            ],
            if (_message != null && image == null)
              Positioned(
                top:
                    MediaQuery.paddingOf(context).top +
                    AppSizes.hubTopBarHeight,
                left: AppSpacing.l,
                right: AppSpacing.l,
                child: AppCallout(
                  message: _message!,
                  actionLabel: l10n.commonClose,
                  onAction: () => setState(() => _message = null),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: context.colors.surface,
      shape: AppShapes.card,
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.s),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _message ??
                  (_reading
                      ? context.l10n.circleReading
                      : context.l10n.circleInstruction),
              style: context.textStyles.bodyMedium,
            ),
          ),
          if (_crop != null && _selection == null && !_reading)
            AppButton.text(
              label: context.l10n.commonRetry,
              onPressed: () {
                final selection = CircleSelection.from(_points, _viewport!);
                if (selection != null) unawaited(_read(selection));
              },
            ),
          if (_points.isNotEmpty)
            AppButton.text(
              label: context.l10n.circleReselect,
              onPressed: _reselect,
            ),
          AppIconButton(
            icon: AppIcons.close,
            tooltip: context.l10n.commonClose,
            onPressed: _close,
          ),
        ],
      ),
    ),
  );

  CircleFloatingLayout _layout(BuildContext context) => CircleFloatingLayout(
    viewport: MediaQuery.sizeOf(context),
    padding: MediaQuery.paddingOf(context),
    keyboard: MediaQuery.viewInsetsOf(context),
    anchor: _lasso!.bounds,
    textScale: MediaQuery.textScalerOf(context).scale(1),
    offset: _panelOffset,
  );

  void _movePanel(Offset delta) {
    if (_lasso == null) return;
    final layout = _layout(context);
    setState(
      () => _panelOffset =
          layout.clamp(layout.panel.shift(delta)).topLeft -
          layout.origin.topLeft,
    );
  }

  Widget _capsule(BuildContext context) => Padding(
    key: const ValueKey('circle-thinking-capsule'),
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
    child: Row(
      children: [
        Expanded(
          child: AiStatusLine(
            label: _reading
                ? context.l10n.circleReading
                : context.l10n.circleThinking,
          ),
        ),
        AppIconButton(
          key: const ValueKey('circle-capsule-reselect'),
          icon: AppIcons.crop,
          tooltip: context.l10n.circleReselect,
          onPressed: _reselect,
        ),
        AppIconButton(
          key: const ValueKey('circle-capsule-close'),
          icon: AppIcons.close,
          tooltip: context.l10n.commonClose,
          onPressed: _close,
        ),
      ],
    ),
  );

  Widget _readingError(BuildContext context) => _message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.circleAskTitle,
                      style: context.textStyles.titleMedium,
                    ),
                  ),
                  AppIconButton(
                    icon: AppIcons.close,
                    tooltip: context.l10n.commonClose,
                    onPressed: _close,
                  ),
                ],
              ),
              Expanded(
                child: Center(
                  child: Text(_message!, style: context.textStyles.bodyMedium),
                ),
              ),
              Wrap(
                spacing: AppSpacing.s,
                children: [
                  AppButton.text(
                    label: context.l10n.circleReselect,
                    onPressed: _reselect,
                  ),
                  AppButton.outline(
                    label: context.l10n.commonRetry,
                    onPressed: () {
                      if (_lasso != null) unawaited(_read(_lasso!));
                    },
                  ),
                ],
              ),
            ],
          ),
        );

  Widget _panel(BuildContext context) {
    final generation = _generation;
    return CircleAskPanel(
      key: ValueKey(_sessionId),
      sessionId: _sessionId!,
      archiveOrigin: _archiveOrigin,
      question: context.l10n.circleQuestion,
      selection: _selection!,
      onClose: _close,
      onReselect: _reselect,
      onNextStep: (b) => unawaited(_nextStep(b)),
      onResponseShown: _onHelpReceived,
      onReady: () {
        if (_current(generation) && !_panelReady) {
          setState(() => _panelReady = true);
        }
      },
      responseVisible: _panelVisible,
      onDragBy: _movePanel,
      preview: Row(
        key: const ValueKey('circle-selection-message'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Image.memory(
            _crop!,
            width: AppSizes.circlePreview,
            height: AppSizes.circlePreview,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.circleRecognized,
                  style: context.textStyles.labelSmall,
                ),
                MathText(
                  circleMathSource(_selection!.text),
                  style: context.textStyles.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CirclePainter extends CustomPainter {
  _CirclePainter(this.points, this.color);
  final List<Offset> points;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppSpacing.xs,
    );
  }

  @override
  bool shouldRepaint(_CirclePainter oldDelegate) => true;
}
