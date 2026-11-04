import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/ink/ink_canvas.dart';
import '../../../shared/ink/ink_controller.dart';
import '../../../shared/ink/ink_fit.dart';
import '../../../shared/ink/ink_models.dart';
import '../../../shared/ink/ink_surface.dart';
import '../../../shared/ink/ink_tool_tray.dart';
import '../domain/capture_models.dart';
import 'capture_flow_controller.dart';

/// 手写提问：把题目写在画布上，导出为图片后走与拍照相同的识别流程。
///
/// [initialStrokes]：从讲题页草稿纸的「当新题问」带过来的笔迹（docs/product/features/tutor.md「当新题问」），
/// 进来时已经在画布上；画布放不下就等比缩小。识别仍由学生在这里点「识别」。
class HandwriteQuestionPage extends ConsumerStatefulWidget {
  const HandwriteQuestionPage({super.key, this.initialStrokes = const []});

  final List<InkStroke> initialStrokes;

  @override
  ConsumerState<HandwriteQuestionPage> createState() =>
      _HandwriteQuestionPageState();
}

class _HandwriteQuestionPageState extends ConsumerState<HandwriteQuestionPage> {
  final _ink = InkController();
  final _canvasKey = GlobalKey();

  /// 正在把写的内容整理成图片（盖一层"处理中"）。识别在拍题讲题页里进行，
  /// 从那边返回时这里不能还盖着遮罩，所以不看流程里的 busy。
  bool _working = false;
  VoidCallback? _releaseSource;

  @override
  void initState() {
    super.initState();
    // 构建阶段不能修改 Provider，放到首帧之后重置上一次的拍题流程
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(captureFlowProvider.notifier).reset();
      _loadInitialStrokes();
    });
  }

  /// 画布排好版以后才知道多大，所以等首帧之后再放笔迹。
  void _loadInitialStrokes() {
    if (widget.initialStrokes.isEmpty) return;
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    _ink.load(fitStrokesInto(widget.initialStrokes, box.size));
  }

  @override
  void dispose() {
    _releaseSource?.call();
    _ink.dispose();
    super.dispose();
  }

  Future<void> _recognize() async {
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (_working || box == null || _ink.strokes.isEmpty) return;
    setState(() => _working = true);
    final image = await InkCanvas.renderForRecognition(
      _ink.strokes,
      size: box.size,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) {
      if (mounted) setState(() => _working = false);
      return;
    }
    if (!mounted) return;

    // 图片整理好就进拍题讲题页，识别在那边进行；等待时退出也释放后台源图。
    final flow = ref.read(captureFlowProvider.notifier);
    final loading = flow.begin(
      data.buffer.asUint8List(),
      CaptureSource.handwriting,
    );
    final release = flow.retainSource();
    _releaseSource = release;
    try {
      final ok = await loading;
      if (!mounted) return;
      setState(() => _working = false);
      if (ok) {
        await context.push(AppRoutes.solve);
      } else {
        final error = ref.read(captureFlowProvider).error;
        showAppToast(
          context,
          context.l10n.errorMessage(error ?? Exception()),
          tone: AppTone.hint,
          icon: AppIcons.alert,
        );
      }
    } finally {
      release();
      if (identical(_releaseSource, release)) _releaseSource = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = _working;
    return AppScaffold(
      title: Text(l10n.handwriteTitle),
      background: const HandwritingBackground(),
      body: Stack(
        children: [
          SafeArea(
            top: false,
            child: PageBody(
              maxWidth: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: context.appColors.scratchPaper,
                      shape: AppShapes.panel,
                    ),
                    child: ClipRSuperellipse(
                      borderRadius: AppRadii.panel,
                      child: InkSurface(
                        key: _canvasKey,
                        controller: _ink,
                        showGrid: false,
                        showPaper: false,
                      ),
                    ),
                  ),
                  Positioned(
                    left: AppSpacing.m,
                    right: AppSpacing.m,
                    bottom: AppSpacing.xl,
                    child: Center(
                      child: InkToolTray(
                        controller: _ink,
                        actions: [
                          InkTrayAction(
                            label: l10n.handwriteRecognize,
                            icon: AppIcons.scanDocument,
                            onPressed: busy ? null : _recognize,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (busy) BusyOverlay(message: l10n.captureProcessing),
        ],
      ),
    );
  }
}
