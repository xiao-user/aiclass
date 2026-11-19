import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../ink/ink_controller.dart';
import '../ink/ink_reading.dart';
import '../ink/scratchpad_layer.dart';

class QuestionWorkspace extends StatelessWidget {
  const QuestionWorkspace({
    super.key,
    required this.question,
    required this.answer,
    required this.scrollKey,
    this.scrollPrefix = 'question',
    this.actions,
    this.scratch,
    this.scratchOpen = false,
    this.onScratchOpenChanged,
    this.onScratchRead,
  });
  final Widget question;
  final Widget answer;
  final Widget? actions;
  final String scrollKey;
  final String scrollPrefix;
  final InkController? scratch;
  final bool scratchOpen;
  final ValueChanged<bool>? onScratchOpenChanged;
  final ValueChanged<InkReading>? onScratchRead;

  @override
  Widget build(BuildContext context) {
    final wide = context.windowSize.atLeastExpanded;
    const margin = EdgeInsets.all(AppSpacing.l);
    final Widget content = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 4,
                child: AppCard(
                  padding: EdgeInsets.zero,
                  child: SingleChildScrollView(
                    key: ValueKey('$scrollPrefix-question-$scrollKey'),
                    padding: const EdgeInsets.only(
                      bottom: AppSizes.fabClearance,
                    ),
                    child: question,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.l),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        key: ValueKey('$scrollPrefix-answer-$scrollKey'),
                        child: answer,
                      ),
                    ),
                    if (actions != null) ...[
                      const SizedBox(height: AppSpacing.l),
                      actions!,
                    ],
                  ],
                ),
              ),
            ],
          )
        : SingleChildScrollView(
            key: ValueKey('$scrollPrefix-content-$scrollKey'),
            padding: const EdgeInsets.only(bottom: AppSizes.fabClearance),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(padding: EdgeInsets.zero, child: question),
                const SizedBox(height: AppSpacing.l),
                answer,
              ],
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ScratchpadLayer(
            controller: scratch,
            open: scratchOpen,
            onOpenChanged: onScratchOpenChanged ?? (_) {},
            margin: margin,
            onRead: onScratchRead,
            child: Padding(padding: margin, child: content),
          ),
        ),
        if (!wide && actions != null)
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.l,
              right: AppSpacing.l,
              bottom: AppSpacing.l,
            ),
            child: actions!,
          ),
      ],
    );
  }
}
