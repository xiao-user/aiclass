import 'dart:async';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../classroom_controller.dart';

class ClassroomRevealView extends ConsumerStatefulWidget {
  const ClassroomRevealView({
    super.key,
    required this.results,
    required this.aiAllowed,
  });

  final List<({cp.ItemRevealedBody body, cp.ItemPublic? item})> results;

  final bool aiAllowed;

  @override
  ConsumerState<ClassroomRevealView> createState() =>
      _ClassroomRevealViewState();
}

class _ClassroomRevealViewState extends ConsumerState<ClassroomRevealView> {
  final Set<String> _felt = {};
  String? _opening;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _feel());
  }

  @override
  void didUpdateWidget(ClassroomRevealView oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _feel());
  }

  void _feel() {
    if (!mounted) return;
    final fresh = widget.results
        .where((r) => _felt.add(r.body.itemId))
        .toList();
    final graded = fresh
        .map((r) => r.body.yours.correct)
        .whereType<bool>()
        .toList();
    if (graded.isEmpty) return;
    context.feedback.fire(
      graded.contains(false) ? FeedbackEvent.wrong : FeedbackEvent.correct,
    );
  }

  Future<void> _fix(String itemId) async {
    if (_opening != null) return;
    setState(() => _opening = itemId);
    final controller = ref.read(classroomControllerProvider.notifier);
    try {
      final sessionId = await controller.startCorrection(itemId);
      if (sessionId != null && mounted) {
        await context.push(AppRoutes.tutor(sessionId));
      }
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final many = widget.results.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, result) in widget.results.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.l),
          _ResultCard(
            title: many || result.item?.printedNumber != null
                ? l10n.classroomItemN(result.item?.printedNumber ?? index + 1)
                : null,
            body: result.body,
            fixable:
                result.item != null &&
                result.body.evidence == cp.EvidenceKind.objective,
            aiAllowed: widget.aiAllowed,
            opening: _opening == result.body.itemId,
            onFix: () => unawaited(_fix(result.body.itemId)),
          ),
        ],
      ],
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.title,
    required this.body,
    required this.fixable,
    required this.aiAllowed,
    required this.opening,
    required this.onFix,
  });

  final String? title;
  final cp.ItemRevealedBody body;

  final bool fixable;
  final bool aiAllowed;
  final bool opening;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final yours = body.yours;
    final graded = body.key is! cp.AnswerKeyNone;
    final (tone, verdict) = switch ((yours.answer, yours.correct)) {
      (null, _) => (AppTone.neutral, l10n.classroomNotSubmitted),
      (_, true) => (AppTone.success, l10n.classroomCorrect),
      (_, false) => (AppTone.corrective, l10n.classroomWrong),
      (_, null) => (AppTone.neutral, l10n.classroomNotGraded),
    };
    final solution = body.solution;
    return AppCard(
      tone: tone,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                tone.icon,
                size: AppIconSizes.m,
                color: context.tone(tone).onContainer,
              ),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  title == null ? verdict : '$title · $verdict',
                  style: context.textStyles.titleMedium,
                ),
              ),
            ],
          ),
          if (graded && body.key.answerLabel.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.m),
            MathText(
              l10n.classroomKey(body.key.answerLabel),
              style: context.textStyles.bodyLarge,
            ),
          ],
          if (graded && body.evidence == cp.EvidenceKind.activityOnly) ...[
            const SizedBox(height: AppSpacing.s),
            Text(
              l10n.classroomActivityOnly,
              style: context.textStyles.bodyMedium,
            ),
          ],
          if (solution != null && solution.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.m),
            MathText(solution, style: context.textStyles.bodyMedium),
          ],
          if (yours.correct == false && fixable) ...[
            const SizedBox(height: AppSpacing.l),
            if (aiAllowed)
              AppButton.tonal(
                tone: AppTone.brand,
                icon: AppIcons.ai,
                label: l10n.classroomAiFix,
                loading: opening,
                onPressed: onFix,
              )
            else
              Text(
                l10n.classroomAiAfterClass,
                style: context.textStyles.bodyMedium,
              ),
          ],
        ],
      ),
    );
  }
}
