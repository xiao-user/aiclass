import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/skill_catalog.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';
import 'practice_flow_controller.dart';
import 'start_practice.dart' show minGeneratedSet;

class PracticeGeneratingPage extends ConsumerStatefulWidget {
  const PracticeGeneratingPage({super.key, required this.kpId, this.skillId});

  final String? kpId;

  final String? skillId;

  static const pollEvery = Duration(seconds: 3);

  static const maxPolls = 60;

  @override
  ConsumerState<PracticeGeneratingPage> createState() =>
      _PracticeGeneratingPageState();
}

class _PracticeGeneratingPageState
    extends ConsumerState<PracticeGeneratingPage> {
  GenerateStatus? _status;
  Timer? _timer;
  int _polls = 0;
  bool _finished = false;

  List<String>? _wrong;

  Map<String, String>? _stems;

  @override
  void initState() {
    super.initState();
    if (widget.kpId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_poll());
      });
    }
  }

  @override
  void dispose() {
    _finished = true;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_finished) return;
    _polls++;
    final kpId = widget.kpId!;
    final repository = ref.read(practiceRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final catalogPromise = ref.read(knowledgeCatalogProvider.future);
    final mistakes = ref.read(mistakeRepositoryProvider);
    final flow = ref.read(practiceFlowProvider.notifier);
    final router = GoRouter.of(context);
    final toaster = AppToaster.of(context);
    final l10n = context.l10n;

    void leave(String message) {
      _finished = true;
      showAppToastOn(toaster, message, tone: AppTone.hint);
      if (router.canPop()) router.pop();
    }

    try {
      final catalog = await catalogPromise;
      final point = catalog.byId(kpId);
      if (point == null) {
        if (mounted) leave(l10n.practiceGenerateUnavailable);
        return;
      }
      final service = await servicePromise;
      final snapshot = await service.snapshot();
      final seen = await service.seenProblemIds();
      final wrong = _wrong ??= await service.wrongProblemIds(
        subject: point.subject,
      );
      final status = await repository.generate(
        GenerateQuery.from(
          snapshot,
          subject: point.subject,
          kp: kpId,
          skill: widget.skillId,
          seen: seen,
          wrong: wrong,
        ),
      );
      if (status.focus.isNotEmpty && _stems == null) {
        final entries = await mistakes.getAll();
        _stems = {for (final e in entries) e.problem.id: e.problem.stem};
      }
      if (_finished || !mounted) return;
      setState(() => _status = status);
      if (status.enough) {
        final plan = (await repository.recommend(
          RecommendQuery.from(
            snapshot,
            seen: seen,
            subject: point.subject,
            kinds: const [PracticeSetKind.chapter],
            kp: kpId,
            skill: widget.skillId,
            wrong: wrong,
          ),
        )).firstOrNull;
        if (_finished || !mounted) return;
        if (plan == null || plan.problems.isEmpty) {
          leave(l10n.practiceGenerateUnavailable);
          return;
        }
        _finished = true;
        unawaited(flow.start(plan));
        unawaited(router.pushReplacement(AppRoutes.practiceSession));
        return;
      }
      if (status.state == GenerateState.unavailable) {
        leave(
          status.reason == GenerateBlocker.cap
              ? l10n.practiceGenerateCap
              : l10n.practiceGenerateUnavailable,
        );
        return;
      }
      if (_polls >= PracticeGeneratingPage.maxPolls) {
        leave(l10n.practiceGenerateUnavailable);
        return;
      }
      _timer = Timer(
        PracticeGeneratingPage.pollEvery,
        () => unawaited(_poll()),
      );
    } catch (error) {
      if (!_finished && mounted) leave(l10n.errorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final kpId = widget.kpId;
    if (kpId == null) {
      return AppScaffold(
        body: EmptyView(
          icon: AppIcons.practice,
          title: l10n.practiceGenerateUnavailable,
        ),
      );
    }
    final skillId = widget.skillId;
    final nameOf = ref.watch(kpNameProvider);
    final point = ref.watch(knowledgeCatalogProvider).value?.byId(kpId);
    final skills = ref.watch(skillCatalogProvider).value;
    final skill = skillId == null ? null : skills?.byId(skillId);
    final name = skill?.name ?? nameOf(kpId);
    final status = _status;
    final need = status?.need ?? minGeneratedSet;
    final ready = (status?.ready ?? 0).clamp(0, need);
    final steps = [
      for (var n = 1; n <= ready; n++)
        AiProcessStep(label: l10n.practiceGeneratingDone(n)),
      if (ready < need)
        AiProcessStep(
          label: l10n.practiceGeneratingRunning(ready + 1),
          running: true,
        ),
    ];
    final current = steps.where((step) => step.running).lastOrNull;
    final stems = _stems ?? const <String, String>{};
    final mistakes = [
      for (final id in status?.focus ?? const <String>[]) ?stems[id],
    ];
    final lessons = skill != null
        ? [skill.name]
        : [
            if (skills != null)
              for (final s in skills.ofKp(kpId))
                if (s.practice) s.name,
          ];
    final title = l10n.practiceGeneratingFor(name);
    return AiProcessPage(
      title: title,
      announce: current == null
          ? title
          : l10n.practiceGeneratingAnnounce(name, current.label),
      steps: steps,
      onBack: () => Navigator.maybePop(context),
      content: AiProcessCard(
        title: point?.chapter ?? name,
        child: mistakes.isNotEmpty
            ? _MistakeList(stems: mistakes)
            : _Rows(icon: AppIcons.textbook, texts: lessons),
      ),
    );
  }
}

class _MistakeList extends StatelessWidget {
  const _MistakeList({required this.stems});

  final List<String> stems;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.practiceGeneratingMistakes,
          style: context.textStyles.labelLarge?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        _Rows(icon: AppIcons.mistakes, texts: stems, maxLines: 2),
      ],
    );
  }
}

class _Rows extends StatelessWidget {
  const _Rows({required this.icon, required this.texts, this.maxLines = 1});

  final IconData icon;
  final List<String> texts;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = context.textStyles.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, text) in texts.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.s),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: AppIconSizes.s, color: colors.onSurfaceVariant),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  text,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
