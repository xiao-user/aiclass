import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/ink/ink_canvas.dart';
import '../../../shared/ink/ink_controller.dart';
import '../../../shared/ink/ink_surface.dart';
import '../../../shared/ink/ink_toolbar.dart';
import '../domain/capture_models.dart';
import 'capture_flow_controller.dart';

/// 手写提问：把题目写在画布上，导出为图片后走与拍照相同的识别流程。
class HandwriteQuestionPage extends ConsumerStatefulWidget {
  const HandwriteQuestionPage({super.key});

  @override
  ConsumerState<HandwriteQuestionPage> createState() =>
      _HandwriteQuestionPageState();
}

class _HandwriteQuestionPageState extends ConsumerState<HandwriteQuestionPage> {
  final _ink = InkController();
  final _canvasKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // 构建阶段不能修改 Provider，放到首帧之后重置上一次的拍题流程
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(captureFlowProvider.notifier).reset();
    });
  }

  @override
  void dispose() {
    _ink.dispose();
    super.dispose();
  }

  Future<void> _recognize() async {
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || _ink.strokes.isEmpty) return;
    final image = await InkCanvas.renderForRecognition(
      _ink.strokes,
      size: box.size,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;

    final flow = ref.read(captureFlowProvider.notifier);
    final ok =
        await flow.load(data.buffer.asUint8List(), CaptureSource.handwriting) &&
        await flow.process() != null &&
        await flow.recognize();
    if (!mounted) return;
    if (ok) {
      await context.push(AppRoutes.confirm);
    } else {
      final error = ref.read(captureFlowProvider).error;
      showAppToast(
        context,
        context.l10n.errorMessage(error ?? Exception()),
        tone: AppTone.hint,
        icon: Icons.error_outline_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = ref.watch(captureFlowProvider.select((s) => s.busy));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.handwriteTitle)),
      body: Stack(
        children: [
          PageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.handwriteHint, style: context.textStyles.bodyLarge),
                const SizedBox(height: AppSpacing.m),
                InkToolbar(controller: _ink),
                const SizedBox(height: AppSpacing.s),
                Expanded(
                  child: ClipRRect(
                    borderRadius: AppRadii.card,
                    child: InkSurface(
                      key: _canvasKey,
                      controller: _ink,
                      showGrid: false,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (busy) BusyOverlay(message: l10n.captureRecognizing),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: _ink,
        builder: (context, _) => AppActionBar(
          actions: [
            AppButton.primary(
              onPressed: busy || _ink.strokes.isEmpty ? null : _recognize,
              icon: Icons.document_scanner_outlined,
              label: l10n.handwriteRecognize,
            ),
          ],
        ),
      ),
    );
  }
}
