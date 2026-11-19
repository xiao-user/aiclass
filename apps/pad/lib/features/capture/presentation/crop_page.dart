import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import 'capture_flow_controller.dart';
import 'widgets/quad_editor.dart';

class CropPage extends ConsumerStatefulWidget {
  const CropPage({super.key});

  @override
  ConsumerState<CropPage> createState() => _CropPageState();
}

class _CropPageState extends ConsumerState<CropPage> {
  int _cornerMoves = 0;
  late final VoidCallback _releaseSource;

  @override
  void initState() {
    super.initState();
    _releaseSource = ref.read(captureFlowProvider.notifier).retainSource();
  }

  @override
  void dispose() {
    _releaseSource();
    super.dispose();
  }

  Future<void> _confirm() async {
    final flow = ref.read(captureFlowProvider.notifier);
    ref.read(analyticsProvider).track('crop_confirm', {
      'corner_moves': _cornerMoves,
    });
    final ok = await flow.submitCrop();
    if (!mounted) return;
    if (ok) {
      context.pushReplacement(AppRoutes.solve);
    } else {
      _showError();
    }
  }

  void _showError() {
    final error = ref.read(captureFlowProvider).error;
    showAppToast(
      context,
      context.l10n.errorMessage(error ?? Exception()),
      tone: AppTone.hint,
      icon: AppIcons.alert,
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

    return AppDarkScope(
      child: AppScaffold(
        title: Text(l10n.cropTitle),
        actions: [
          AppIconButton(
            tooltip: l10n.cropRotate,
            onPressed: state.busy ? null : flow.rotate,
            icon: AppIcons.rotate,
          ),
        ],
        backgroundColor: AppCameraColors.background,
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
            if (state.busy) BusyOverlay(message: l10n.captureProcessing),
          ],
        ),
        bottomBar: AppActionBar(
          leading: Builder(
            builder: (context) =>
                Text(l10n.cropHint, style: context.textStyles.bodyMedium),
          ),
          actions: [
            AppButton.outline(
              onPressed: state.busy ? null : () => context.pop(),
              label: l10n.cropRetake,
            ),
            AppButton.primary(
              onPressed: state.busy ? null : _confirm,
              icon: AppIcons.check,
              label: l10n.cropConfirm,
            ),
          ],
        ),
      ),
    );
  }
}
