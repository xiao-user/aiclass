import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../domain/capture_models.dart';
import 'capture_flow_controller.dart';
import 'widgets/quad_editor.dart';

/// 框题页：拖动四个角框出题目，确认后做透视矫正和识别。
class CropPage extends ConsumerStatefulWidget {
  const CropPage({super.key});

  @override
  ConsumerState<CropPage> createState() => _CropPageState();
}

class _CropPageState extends ConsumerState<CropPage> {
  int _cornerMoves = 0;
  bool _slow = false;
  Timer? _slowTimer;

  @override
  void initState() {
    super.initState();
    // 整页模式自动找到了纸张四角：告诉学生"已经帮你框好了"
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ref.read(captureFlowProvider).autoFramed) return;
      showAppToast(
        context,
        context.l10n.cropAutoFramed,
        tone: AppTone.brand,
        icon: Icons.auto_awesome_outlined,
      );
    });
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

  Future<void> _confirm() async {
    final flow = ref.read(captureFlowProvider.notifier);
    final l10n = context.l10n;
    final state = ref.read(captureFlowProvider);
    ref.read(analyticsProvider).track('crop_confirm', {
      'corner_moves': _cornerMoves,
    });

    final quality = await flow.process();
    if (!mounted) return;
    if (quality == null) {
      _showError();
      return;
    }
    final checkQuality =
        state.source == CaptureSource.camera ||
        state.source == CaptureSource.gallery;
    if (checkQuality && !quality.acceptable) {
      // 点遮罩关掉弹窗按"重拍"处理（返回 null），所以这里不用 showAppConfirm
      final useAnyway = await showAppDialog<bool>(
        context: context,
        builder: (context) => AppDialog(
          icon: Icons.blur_on_rounded,
          tone: AppTone.hint,
          title: quality.isBlurry
              ? l10n.qualityBlurryTitle
              : l10n.qualityLightingTitle,
          message: l10n.qualityMessage,
          actions: [
            AppButton.text(
              onPressed: () => Navigator.pop(context, true),
              label: l10n.qualityUseAnyway,
            ),
            AppButton.primary(
              size: AppButtonSize.medium,
              onPressed: () => Navigator.pop(context, false),
              label: l10n.qualityRetake,
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (useAnyway != true) {
        context.pop();
        return;
      }
    }

    _slowTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _slow = true);
    });
    final ok = await flow.recognize();
    _slowTimer?.cancel();
    if (!mounted) return;
    setState(() => _slow = false);
    if (!ok) {
      _showError();
      return;
    }
    final result = ref.read(captureFlowProvider);
    if (result.mode == CaptureMode.page && result.recognized.length > 1) {
      await context.push(AppRoutes.pick);
      return;
    }
    // 整页只认出一道题：跳过选题页，直接裁出这道题
    if (result.mode == CaptureMode.page) await flow.choose(0);
    if (mounted) await context.push(AppRoutes.confirm);
  }

  void _showError() {
    final error = ref.read(captureFlowProvider).error;
    showAppToast(
      context,
      context.l10n.errorMessage(error ?? Exception()),
      tone: AppTone.hint,
      icon: Icons.error_outline_rounded,
      actionLabel: context.l10n.commonRetry,
      onAction: _confirm,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(captureFlowProvider);
    final flow = ref.read(captureFlowProvider.notifier);
    final prepared = state.prepared;
    final quad = state.quad;
    final page = state.mode == CaptureMode.page;

    return Theme(
      data: AppTheme.dark(),
      child: Scaffold(
        backgroundColor: AppCameraColors.background,
        appBar: AppBar(
          backgroundColor: AppCameraColors.background,
          title: Text(page ? l10n.cropTitlePage : l10n.cropTitle),
          actions: [
            AppIconButton(
              tooltip: l10n.cropRotate,
              onPressed: state.busy ? null : flow.rotate,
              icon: Icons.rotate_90_degrees_cw_outlined,
            ),
          ],
        ),
        body: Stack(
          children: [
            if (prepared != null && quad != null)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: QuadEditor(
                  image: MemoryImage(prepared.bytes),
                  imageSize: Size(
                    prepared.width.toDouble(),
                    prepared.height.toDouble(),
                  ),
                  quad: quad,
                  onChanged: flow.updateQuad,
                  onCornerMoved: () => _cornerMoves++,
                ),
              ),
            if (state.busy)
              BusyOverlay(
                message: switch (state.stage) {
                  CaptureStage.recognizing when page =>
                    l10n.captureRecognizingPage,
                  CaptureStage.recognizing when _slow =>
                    l10n.captureRecognizingSlow,
                  CaptureStage.recognizing => l10n.captureRecognizing,
                  _ => l10n.captureProcessing,
                },
              ),
          ],
        ),
        bottomNavigationBar: AppActionBar(
          // 用 Builder 取到上面 Theme(dark) 的文字样式，否则会用到外层浅色主题的深色字
          leading: Builder(
            builder: (context) => Text(
              page ? l10n.cropHintPage : l10n.cropHint,
              style: context.textStyles.bodyMedium,
            ),
          ),
          actions: [
            AppButton.outline(
              onPressed: state.busy ? null : () => context.pop(),
              label: l10n.cropRetake,
            ),
            AppButton.primary(
              onPressed: state.busy ? null : _confirm,
              icon: Icons.check_rounded,
              label: l10n.cropConfirm,
            ),
          ],
        ),
      ),
    );
  }
}
