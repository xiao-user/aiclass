import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../mistakes/mistakes.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';
import '../domain/capture_models.dart';
import 'capture_flow_controller.dart';

/// 识别确认页：对照原图检查识别结果，可以修改文字、在多道题中选择。
class ConfirmProblemPage extends ConsumerStatefulWidget {
  const ConfirmProblemPage({super.key});

  @override
  ConsumerState<ConfirmProblemPage> createState() => _ConfirmProblemPageState();
}

class _ConfirmProblemPageState extends ConsumerState<ConfirmProblemPage> {
  bool _working = false;

  @override
  void initState() {
    super.initState();
    // 学生核对题目的时间里，让网关先备课；点"开始讲题"时通常已经备好
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepareTutor());
  }

  void _prepareTutor() {
    if (!mounted) return;
    final problem = ref.read(captureFlowProvider).selectedProblem;
    final grade = ref.read(currentProfileProvider)?.grade;
    if (problem != null && grade != null) {
      ref.read(prepareTutorProvider)(problem, grade);
    }
  }

  Future<void> _startTutor(Problem problem) async {
    setState(() => _working = true);
    final session = await ref
        .read(tutorSessionRepositoryProvider)
        .create(problem);
    ref.read(analyticsProvider).track('capture_to_tutor', {
      'problem_id': problem.id,
    });
    ref.read(captureFlowProvider.notifier).reset();
    if (mounted) context.go(AppRoutes.tutor(session.id));
  }

  Future<void> _saveOnly(Problem problem) async {
    setState(() => _working = true);
    final now = ref.read(clockProvider).now();
    await ref
        .read(mistakeRepositoryProvider)
        .save(
          MistakeEntry(
            id: newId(),
            problem: problem,
            source: MistakeSource.manual,
            knowledgePointIds: problem.knowledgePointIds,
            createdAt: now,
            review: const ReviewScheduler().initial(now),
          ),
        );
    ref.read(analyticsProvider).track('mistake_add', {'source': 'manual'});
    ref.read(captureFlowProvider.notifier).reset();
    if (!mounted) return;
    // 先取好 toaster 和文案再跳转：跳转后这个页面的 context 就不能用了
    final toaster = AppToaster.of(context);
    final message = context.l10n.confirmSavedToMistakes;
    context.go(AppRoutes.mistakes);
    showAppToastOn(toaster, message, tone: AppTone.success);
  }

  Future<void> _edit(Problem problem) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: problem.stem);
    final result = await showAppDialog<String>(
      context: context,
      builder: (context) => AppDialog(
        title: l10n.confirmEditTitle,
        maxWidth: AppSizes.dialogWide,
        content: AppTextField(
          controller: controller,
          maxLines: 8,
          minLines: 4,
          autofocus: true,
          helper: l10n.confirmEditHelper,
        ),
        actions: [
          AppButton.text(
            onPressed: () => Navigator.pop(context),
            label: l10n.commonCancel,
          ),
          AppButton.primary(
            size: AppButtonSize.medium,
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            label: l10n.commonSave,
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && result.isNotEmpty) {
      ref.read(captureFlowProvider.notifier).editSelectedStem(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(captureFlowProvider);
    final problem = state.selectedProblem;
    // 整页模式显示选中这道题裁出来的图，否则显示上传的图
    final imageBytes = state.preview ?? state.processed?.bytes;
    final wide = context.windowSize.atLeastExpanded;

    // 离开页面前流程已被重置：保持加载状态，避免闪一下"没有识别到题目"
    if (problem == null && _working) {
      return const AppScaffold(showHeader: false, body: LoadingView());
    }
    if (problem == null) {
      return AppScaffold(
        body: EmptyView(
          icon: AppIcons.recognizeFailed,
          title: l10n.errorRecognitionFailed,
          actionLabel: l10n.cropRetake,
          onAction: () => context.go(AppRoutes.capture),
        ),
      );
    }

    final image = imageBytes == null
        ? const SizedBox.shrink()
        : AppCard(
            padding: EdgeInsets.zero,
            child: InteractiveViewer(
              maxScale: 4,
              child: Image.memory(imageBytes, fit: BoxFit.contain),
            ),
          );

    final details = ListView(
      padding: EdgeInsets.zero,
      children: [
        if (state.selected?.needsReview ?? false) ...[
          AppCallout(tone: AppTone.hint, message: l10n.confirmNeedsReview),
          const SizedBox(height: AppSpacing.l),
        ],
        if (state.mode == CaptureMode.single && state.problems.length > 1) ...[
          Text(
            l10n.confirmMultipleProblems(state.problems.length),
            style: context.textStyles.titleMedium,
          ),
          const SizedBox(height: AppSpacing.m),
          for (var i = 0; i < state.problems.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: ChoiceTile(
                title: MathText(state.problems[i].stem, maxLines: 2),
                selected: i == state.selectedIndex,
                onTap: () => ref.read(captureFlowProvider.notifier).select(i),
              ),
            ),
          const SizedBox(height: AppSpacing.l),
        ],
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    l10n.confirmRecognized,
                    style: context.textStyles.titleMedium,
                  ),
                  const SizedBox(width: AppSpacing.s),
                  if (problem.bankHit)
                    TagChip(
                      label: l10n.confirmBankHit,
                      icon: AppIcons.verified,
                      tone: AppTone.success,
                    ),
                  const Spacer(),
                  AppButton.text(
                    onPressed: () => _edit(problem),
                    size: AppButtonSize.small,
                    icon: AppIcons.edit,
                    label: l10n.confirmEdit,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.m),
              ProblemView(problem: problem),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        Text(
          l10n.confirmCheckHint,
          style: context.textStyles.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );

    return AppScaffold(
      title: Text(l10n.confirmTitle),
      body: PageBody(
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: image),
                  const SizedBox(width: AppSpacing.xl),
                  Expanded(child: details),
                ],
              )
            : Column(
                children: [
                  SizedBox(height: 220, child: image),
                  const SizedBox(height: AppSpacing.l),
                  Expanded(child: details),
                ],
              ),
      ),
      bottomBar: AppActionBar(
        actions: [
          AppButton.outline(
            onPressed: _working ? null : () => _saveOnly(problem),
            label: l10n.confirmSaveOnly,
          ),
          AppButton.primary(
            onPressed: () => _startTutor(problem),
            loading: _working,
            icon: AppIcons.learn,
            label: l10n.confirmStartTutor,
          ),
        ],
      ),
    );
  }
}
