import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/widgets/problem_view.dart';
import '../../../tutor/tutor.dart';
import '../../domain/capture_models.dart';

/// 识别结果卡：拍题讲题页右边对话区的第一条（capture.md「识别结果卡」）。
///
/// 不是 AI 生成的内容，所以没有"AI 生成"标识。置信度低时卡片上面多一条提示；
/// 「改一下」改识别出的文字，「存入错题本」直接加入错题本。
class RecognitionCard extends StatelessWidget {
  const RecognitionCard({
    super.key,
    required this.recognized,
    required this.saved,
    required this.onEdit,
    required this.onSave,
    this.sessionId,
    this.explainEnabled = true,
  });

  final RecognizedProblem recognized;

  /// 已经存入错题本了：按钮变成已存入、不能再点。
  final bool saved;
  final VoidCallback onEdit;
  final VoidCallback onSave;
  final String? sessionId;
  final bool explainEnabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final problem = recognized.problem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (recognized.needsReview) ...[
          AppCallout(tone: AppTone.hint, message: l10n.solveNeedsReview),
          const SizedBox(height: AppSpacing.m),
        ],
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // 标题和"已找到这道题"放不下时换行（字号放大），「改一下」始终靠右
                  Expanded(
                    child: Wrap(
                      spacing: AppSpacing.s,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.solveResultTitle,
                          style: context.textStyles.titleMedium,
                        ),
                        if (problem.bankHit)
                          TagChip(
                            label: l10n.solveBankHit,
                            icon: AppIcons.verified,
                            tone: AppTone.success,
                          ),
                      ],
                    ),
                  ),
                  AppButton.text(
                    onPressed: onEdit,
                    size: AppButtonSize.small,
                    icon: AppIcons.edit,
                    label: l10n.solveEdit,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.m),
              ProblemView(problem: problem),
              const SizedBox(height: AppSpacing.m),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: [
                    ProblemExplainButton(
                      problem: problem,
                      sessionId: sessionId,
                      enabled: explainEnabled,
                    ),
                    AppButton.secondary(
                      onPressed: saved ? null : onSave,
                      size: AppButtonSize.small,
                      icon: saved ? AppIcons.check : AppIcons.bookmark,
                      label: saved
                          ? l10n.solveSavedMistake
                          : l10n.solveSaveMistake,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 「改一下」的弹窗：修改识别出的题干文字。返回新的文字；取消、没改动返回 null。
Future<String?> showEditStemDialog(BuildContext context, String stem) async {
  final result = await showAppDialog<String>(
    context: context,
    builder: (context) => _EditStemDialog(stem: stem),
  );
  if (result == null || result.isEmpty || result == stem.trim()) return null;
  return result;
}

/// 输入框的控制器跟着弹窗走：弹窗关闭时 `showAppDialog` 马上返回，退场动画还在播，
/// 这时控制器不能销毁。
class _EditStemDialog extends StatefulWidget {
  const _EditStemDialog({required this.stem});

  final String stem;

  @override
  State<_EditStemDialog> createState() => _EditStemDialogState();
}

class _EditStemDialogState extends State<_EditStemDialog> {
  late final _controller = TextEditingController(text: widget.stem);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDialog(
      title: l10n.solveEditTitle,
      maxWidth: AppSizes.dialogWide,
      content: AppTextField(
        controller: _controller,
        maxLines: 8,
        minLines: 4,
        autofocus: true,
        helper: l10n.solveEditHelper,
      ),
      actions: [
        AppButton.text(
          onPressed: () => Navigator.pop(context),
          label: l10n.commonCancel,
        ),
        AppButton.primary(
          size: AppButtonSize.medium,
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          label: l10n.commonSave,
        ),
      ],
    );
  }
}
