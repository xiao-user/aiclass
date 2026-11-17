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

/// 「正在出题」（功能区）：数学之外的科目，这一章（或一个细则）没做过的题不够一组时进这里，等网关出题
/// （docs/product/features/subjects.md「正在出题」）。和讲题前的过程页是同一个 [AiProcessPage]：
/// 左边出题进度，右边这次出题的卡片（照着错题出时列出这几道错题，否则列出要出的课 / 节）。
///
/// 每 [pollEvery] 问一次进度（`POST /v1/practice/generate`，问的同时网关会把缺的排进出题队列，带着学生最近
/// 做错的题，multi-subject.md 6.5）；够一组就推一组、换成做题页。出不了（今天的上限、没配模型）、出错或者
/// 问了 [maxPolls] 次还不够，退回上一页并提示。左上角返回随时不等，出好的题留在网关，下次直接用。
class PracticeGeneratingPage extends ConsumerStatefulWidget {
  const PracticeGeneratingPage({super.key, required this.kpId, this.skillId});

  /// 练哪一章；地址里没带（或者不认识）时页面只显示"出不了题"。
  final String? kpId;

  /// 只练这一章里的这个细则。
  final String? skillId;

  static const pollEvery = Duration(seconds: 3);

  /// 大约 3 分钟。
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

  /// 最近做错、还没做对的题：第一次问时取，之后每次都带上（等的这一会儿不会变）。
  List<String>? _wrong;

  /// 照着出的错题的题干（题号 → 题干），从错题本取；网关第一次说照着错题出时取一次。
  Map<String, String>? _stems;

  @override
  void initState() {
    super.initState();
    // 第一次问要用到 context（路由、提示条、文案）：等第一帧建好再问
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
    // 这里有 await：依赖和要用的句柄都先取好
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
    // 出好一道多一行 ✓，正在出的一行有星光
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

/// 照着出的这几道错题：小标题加每道题题干的开头。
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

/// 一行一项：前面一个小图标。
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
