import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/widgets/problem_view.dart';
import '../../../tutor/tutor.dart';
import '../../domain/capture_models.dart';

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

Future<String?> showEditStemDialog(BuildContext context, String stem) async {
  final result = await showAppDialog<String>(
    context: context,
    builder: (context) => _EditStemDialog(stem: stem),
  );
  if (result == null || result.isEmpty || result == stem.trim()) return null;
  return result;
}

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
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          label: l10n.commonSave,
        ),
      ],
    );
  }
}
