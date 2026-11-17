import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/skill_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/domain/skill.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';
import 'practice_flow_controller.dart';
import 'start_practice.dart';

/// 一个知识点（一章）的页面：掌握度、先要学会的、「练这一章」、这一章的全部题目。
///
/// 数学之外的科目没有题库：下面不列题，列这一章的目录（课 / 节），能出题的条目点了就练它；打开时请网关
/// 先出这一章的题（docs/product/features/subjects.md「点开一章」）。
class KpPage extends ConsumerStatefulWidget {
  const KpPage({super.key, required this.kpId});

  final String kpId;

  @override
  ConsumerState<KpPage> createState() => _KpPageState();
}

class _KpPageState extends ConsumerState<KpPage> {
  static const _pageSize = 20;

  ProblemType? _type;
  final _problems = <Problem>[];
  int _total = 0;
  bool _loading = true;
  bool _starting = false;
  AppException? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    final repository = ref.read(practiceRepositoryProvider);
    final catalogPromise = ref.read(knowledgeCatalogProvider.future);
    final servicePromise = ref.read(learningServiceProvider.future);
    if (reset) {
      setState(() {
        _problems.clear();
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loading = true);
    }
    try {
      final subject = (await catalogPromise).subjectOf(widget.kpId);
      if (subject != Subject.math) {
        if (!mounted) return;
        setState(() => _loading = false);
        if (reset) unawaited(_prefetch(repository, servicePromise, subject));
        return;
      }
      final page = await repository.listProblems(
        kp: widget.kpId,
        type: _type,
        offset: _problems.length,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _problems.addAll(page.problems);
        _total = page.total;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = AppException.from(error);
        _loading = false;
      });
    }
  }

  /// 别的科目：请网关先出这一章的题，不等结果；失败了不提示（开始练时还会再出）。
  Future<void> _prefetch(
    PracticeRepository repository,
    Future<LearningService> servicePromise,
    Subject subject,
  ) async {
    try {
      final service = await servicePromise;
      final snapshot = await service.snapshot();
      final seen = await service.seenProblemIds();
      final wrong = await service.wrongProblemIds(subject: subject);
      await repository.generate(
        GenerateQuery.from(
          snapshot,
          subject: subject,
          kp: widget.kpId,
          seen: seen,
          wrong: wrong,
        ),
      );
    } on Object {
      // 预先出题只是为了少等一会儿
    }
  }

  /// 别的科目：练目录里的一条（细则）。
  Future<void> _practiceSkill(Skill skill) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await startSkillPractice(context, ref, skill);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// 开始一组练习（这一章的一组，或者其中的一道）。
  Future<void> _practice({Problem? only}) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      if (only == null) {
        await startKpPractice(context, ref, widget.kpId);
        return;
      }
      final flow = ref.read(practiceFlowProvider.notifier);
      final plan = _single(only, ref.read(clockProvider).now());
      unawaited(flow.start(plan));
      await context.push(AppRoutes.practiceSession);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// 只做其中一道题：一组只有一道。难度按中等算，判分之后以网关给的为准。
  PracticeSetPlan _single(Problem problem, DateTime now) {
    final kps = problem.knowledgePointIds.isEmpty
        ? [widget.kpId]
        : problem.knowledgePointIds;
    return PracticeSetPlan(
      id: 'single-${problem.id}-${now.microsecondsSinceEpoch}',
      kind: PracticeSetKind.chapter,
      focusKp: widget.kpId,
      predictedSuccess: 0.65,
      problems: [
        PlannedProblem(
          id: problem.id,
          kpIds: kps,
          focusKp: widget.kpId,
          difficulty: 2,
          type: problem.type,
          figures: problem.figures.isNotEmpty,
          role: PlanRole.focus,
          predicted: 0.65,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final point = catalog?.byId(widget.kpId);
    final snapshot = ref.watch(learningSnapshotProvider).value;
    final nameOf = ref.watch(kpNameProvider);
    if (point == null) {
      return AppScaffold(
        title: Text(l10n.practiceTitle),
        body: const LoadingView(),
      );
    }

    final status = snapshot?.statusOf(point.id) ?? KpStatus.notStarted;
    final mastery = snapshot?.masteryOf(point.id);
    final mistakes = (ref.watch(allMistakesProvider).value ?? const []).where(
      (m) => m.isActive && m.knowledgePointIds.contains(point.id),
    );
    final weak = snapshot?.graph.weakAncestor(point.id, snapshot.mastery);
    // 别的科目：题由网关按需出，「练这一章」一直能点；下面列目录不列题
    final generated = point.subject != Subject.math;
    final contents = generated
        ? ref.watch(skillCatalogProvider).value?.ofKp(point.id) ??
              const <Skill>[]
        : const <Skill>[];

    return AppScaffold(
      title: Text(point.name),
      body: SingleChildScrollView(
        child: PageBody(
          maxWidth: AppSizes.contentMedium,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                padding: AppInsets.cardRoomy,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        MasteryRing(
                          value: mastery,
                          emptyLabel: l10n.kpStatusNotStarted,
                          tone: status.tone,
                        ),
                        const SizedBox(width: AppSpacing.xl),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                point.chapter,
                                style: context.textStyles.bodyMedium?.copyWith(
                                  color: context.colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.s),
                              TagChip(
                                label: l10n.kpStatusLabel(status),
                                icon: status.icon,
                                tone: status.tone,
                              ),
                              if (mistakes.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.s),
                                Text(
                                  l10n.practiceKpMistakes(mistakes.length),
                                  style: context.textStyles.bodyMedium,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.l),
                    AppButton.primary(
                      label: l10n.practiceKpPractice,
                      loading: _starting,
                      onPressed: !generated && _total == 0 && !_loading
                          ? null
                          : _practice,
                    ),
                  ],
                ),
              ),
              if (weak != null) ...[
                const SizedBox(height: AppSpacing.l),
                AppCallout(
                  tone: AppTone.corrective,
                  icon: AppIcons.route,
                  message: l10n.practiceKpWeakPrerequisite(nameOf(weak)),
                  actionLabel: l10n.practiceStruggleAction,
                  onAction: () => context.push(AppRoutes.practiceKp(weak)),
                ),
              ],
              if (point.prerequisiteIds.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: l10n.practiceKpPrerequisites),
                Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: [
                    for (final id in point.prerequisiteIds)
                      _PrerequisiteChip(id: id, snapshot: snapshot),
                  ],
                ),
              ],
              if (generated && contents.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: l10n.practiceKpContents),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final skill in contents)
                        AppListTile(
                          title: Text(skill.name),
                          trailing: skill.practice
                              ? Icon(
                                  AppIcons.play,
                                  color: context.colors.primary,
                                  semanticLabel: l10n.practiceKpPracticeSkill,
                                )
                              : null,
                          onTap: skill.practice
                              ? () => _practiceSkill(skill)
                              : null,
                        ),
                    ],
                  ),
                ),
              ],
              if (!generated) ...[
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: l10n.practiceKpAllProblems),
                Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: [
                    AppChip(
                      label: l10n.practiceKpFilterAll,
                      selected: _type == null,
                      onPressed: () => _setType(null),
                    ),
                    for (final type in ProblemType.values)
                      AppChip(
                        label: l10n.problemTypeLabel(type),
                        selected: _type == type,
                        onPressed: () => _setType(type),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.m),
                _ProblemList(
                  problems: _problems,
                  total: _total,
                  loading: _loading,
                  error: _error,
                  pageSize: _pageSize,
                  onMore: _load,
                  onRetry: () => _load(reset: _problems.isEmpty),
                  onTap: (problem) => _practice(only: problem),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _setType(ProblemType? type) {
    if (_type == type) return;
    _type = type;
    unawaited(_load(reset: true));
  }
}

class _PrerequisiteChip extends StatelessWidget {
  const _PrerequisiteChip({required this.id, required this.snapshot});

  final String id;
  final LearningSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = snapshot?.statusOf(id) ?? KpStatus.notStarted;
    final mastery = snapshot?.masteryOf(id);
    return Consumer(
      builder: (context, ref, _) => AppChip(
        label: [
          ref.watch(kpNameProvider)(id),
          mastery == null
              ? l10n.kpStatusNotStarted
              : '${(mastery * 100).round()}%',
        ].join(' · '),
        icon: status.icon,
        onPressed: () => context.push(AppRoutes.practiceKp(id)),
      ),
    );
  }
}

class _ProblemList extends StatelessWidget {
  const _ProblemList({
    required this.problems,
    required this.total,
    required this.loading,
    required this.error,
    required this.pageSize,
    required this.onMore,
    required this.onRetry,
    required this.onTap,
  });

  final List<Problem> problems;
  final int total;
  final bool loading;
  final AppException? error;
  final int pageSize;
  final VoidCallback onMore;
  final VoidCallback onRetry;
  final ValueChanged<Problem> onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (error != null && problems.isEmpty) {
      return ErrorView(
        message: l10n.errorMessage(error!),
        retryLabel: l10n.commonRetry,
        onRetry: onRetry,
      );
    }
    if (problems.isEmpty && loading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: LoadingView(),
      );
    }
    if (problems.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          l10n.practiceChapterNoProblems,
          style: context.textStyles.bodyLarge,
          textAlign: TextAlign.center,
        ),
      );
    }
    final remaining = total - problems.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < problems.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.s),
          AppCard(
            onTap: () => onTap(problems[i]),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            l10n.practiceKpProblemTitle(i + 1),
                            style: context.textStyles.labelLarge,
                          ),
                          const SizedBox(width: AppSpacing.s),
                          TagChip(
                            label: l10n.problemTypeLabel(problems[i].type),
                          ),
                          if (problems[i].figures.isNotEmpty) ...[
                            const SizedBox(width: AppSpacing.xs),
                            TagChip(
                              label: l10n.practiceKpFigure,
                              icon: AppIcons.gallery,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      MathText(
                        problems[i].stem,
                        maxLines: 2,
                        style: context.textStyles.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
                Icon(AppIcons.play, color: context.colors.primary),
              ],
            ),
          ),
        ],
        if (remaining > 0) ...[
          const SizedBox(height: AppSpacing.m),
          Align(
            child: AppButton.secondary(
              label: l10n.practiceKpLoadMore(
                remaining < pageSize ? remaining : pageSize,
              ),
              loading: loading,
              onPressed: onMore,
            ),
          ),
        ],
      ],
    );
  }
}
