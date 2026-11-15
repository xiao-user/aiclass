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
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';
import 'practice_flow_controller.dart';

/// 「正在出题」（功能区）：数学之外的科目，这一章（或一个细则）没做过的题不够一组时进这里，等网关出题
/// （docs/product/features/subjects.md「正在出题」）。
///
/// 每 [pollEvery] 问一次进度（`POST /v1/practice/generate`，问的同时网关会把缺的排进出题队列）；够一组就
/// 推一组、换成做题页。出不了（今天的上限、没配模型）、出错或者问了 [maxPolls] 次还不够，退回上一页并提示。
/// 左上角返回随时不等，出好的题留在网关，下次直接用。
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
      final status = await repository.generate(
        GenerateQuery(
          subject: point.subject,
          grade: snapshot.grade,
          kp: kpId,
          skill: widget.skillId,
          seen: seen,
        ),
      );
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
    final skillId = widget.skillId;
    final nameOf = ref.watch(kpNameProvider);
    final skill = skillId == null
        ? null
        : ref.watch(skillCatalogProvider).value?.byId(skillId);
    final status = _status;
    return AppScaffold(
      title: Text(l10n.practiceGeneratingTitle),
      body: kpId == null
          ? EmptyView(
              icon: AppIcons.practice,
              title: l10n.practiceGenerateUnavailable,
            )
          : Column(
              children: [
                Expanded(
                  child: ThinkingView(
                    message: l10n.practiceGeneratingFor(
                      skill?.name ?? nameOf(kpId),
                    ),
                  ),
                ),
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                    child: Text(
                      l10n.practiceGeneratingProgress(
                        status.ready.clamp(0, status.need),
                        status.need,
                      ),
                      textAlign: TextAlign.center,
                      style: context.textStyles.titleMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
