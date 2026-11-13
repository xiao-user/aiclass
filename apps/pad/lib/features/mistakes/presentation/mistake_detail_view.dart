import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/skill_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../practice/practice.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';
import '../data/mistake_attachment_picker.dart';
import '../data/mistake_providers.dart';
import '../domain/mistake_entry.dart';
import 'widgets/mistake_draft_card.dart';

part 'mistake_analysis_panel.dart';

enum _EditAction { redo, mastery, delete }

/// 题面和信息保持在原位，解析仅在题面区域展开。
class MistakeDetailView extends ConsumerStatefulWidget {
  const MistakeDetailView({
    super.key,
    required this.mistakeId,
    this.mistakeIds,
    this.onDeleted,
  });
  final String mistakeId;
  final List<String>? mistakeIds;
  final VoidCallback? onDeleted;
  @override
  ConsumerState<MistakeDetailView> createState() => _MistakeDetailViewState();
}

class _MistakeDetailViewState extends ConsumerState<MistakeDetailView> {
  bool _analysisOpen = false;
  bool _revealed = false;
  bool _imageBusy = false;
  List<String>? _queue;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).track('mistake_view');
  }

  @override
  void didUpdateWidget(MistakeDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mistakeId != widget.mistakeId) {
      _analysisOpen = false;
      _revealed = false;
      ref.read(analyticsProvider).track('mistake_view');
    }
  }

  Future<void> _redo(MistakeEntry entry) async {
    final store = ref.read(tutorSessionRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final session = await store.create(entry.problem);
    await store.save(session.copyWith(mistakeId: entry.id));
    analytics.track('mistake_redo');
    if (mounted) await context.push(AppRoutes.tutor(session.id));
  }

  Future<void> _toggleMastered(MistakeEntry entry) async {
    final now = ref.read(clockProvider).now();
    final repository = ref.read(mistakeRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final toaster = AppToaster.of(context);
    final l10n = context.l10n;
    final updated = entry.isActive
        ? entry.copyWith(masteredAt: now)
        : entry.copyWith(
            masteredAt: null,
            review: entry.review.copyWith(dueAt: now),
          );
    await repository.save(updated);
    if (!entry.isActive) return;
    analytics.track('mistake_mark_mastered');
    showAppToastOn(
      toaster,
      l10n.mistakesMarkedMastered,
      tone: AppTone.success,
      actionLabel: l10n.commonUndo,
      onAction: () => unawaited(repository.save(entry)),
    );
  }

  Future<void> _delete(MistakeEntry entry) async {
    final l10n = context.l10n;
    final repository = ref.read(mistakeRepositoryProvider);
    final images = ref.read(problemImageStoreProvider);
    final analytics = ref.read(analyticsProvider);
    final ok = await showAppConfirm(
      context: context,
      title: l10n.mistakesDeleteTitle,
      message: l10n.mistakesDeleteMessage,
      confirmLabel: l10n.commonDelete,
      cancelLabel: l10n.commonCancel,
      destructive: true,
    );
    if (!ok || !mounted) return;
    // 附图是这条错题自己的文件：记录删掉以后一并清掉，不留无主文件
    final latest = await repository.getById(entry.id) ?? entry;
    await repository.delete(entry.id);
    for (final path in latest.explanationImagePaths) {
      await images.delete(path);
    }
    analytics.track('mistake_delete');
    if (mounted) widget.onDeleted?.call();
  }

  Future<void> _removeImage(MistakeEntry entry, String path) async {
    final l10n = context.l10n;
    final repository = ref.read(mistakeRepositoryProvider);
    final images = ref.read(problemImageStoreProvider);
    final ok = await showAppConfirm(
      context: context,
      title: l10n.mistakesRemoveImageTitle,
      message: l10n.mistakesRemoveImageMessage,
      confirmLabel: l10n.mistakesRemoveImage,
      cancelLabel: l10n.commonCancel,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      // 先改记录、再删文件：中途出错只会留下无主文件，不会留下指向空文件的记录
      final latest = await repository.getById(entry.id);
      if (latest != null) {
        await repository.save(
          latest.copyWith(
            explanationImagePaths: [
              for (final item in latest.explanationImagePaths)
                if (item != path) item,
            ],
          ),
        );
      }
      await images.delete(path);
    } catch (error) {
      if (mounted) {
        showAppToast(
          context,
          context.l10n.errorMessage(error),
          tone: AppTone.hint,
        );
      }
    }
  }

  Future<void> _editNote(MistakeEntry entry) async {
    final controller = TextEditingController(text: entry.explanationNote ?? '');
    final repository = ref.read(mistakeRepositoryProvider);
    final note = await showAppDialog<String>(
      context: context,
      builder: (context) => AppDialog(
        title: context.l10n.mistakesEditNote,
        content: SingleChildScrollView(
          child: AppTextField(
            controller: controller,
            hint: context.l10n.mistakesNoteHint,
            minLines: 4,
            maxLines: 8,
            maxLength: 4000,
          ),
        ),
        actions: [
          AppButton.text(
            onPressed: () => Navigator.pop(context),
            label: context.l10n.commonCancel,
          ),
          AppButton.primary(
            onPressed: () => Navigator.pop(context, controller.text),
            label: context.l10n.commonSave,
          ),
        ],
      ),
    );
    unawaited(
      Future<void>.delayed(AppMotion.slow).then((_) => controller.dispose()),
    );
    if (note == null || !mounted) return;
    try {
      final latest = await repository.getById(entry.id);
      if (latest != null) {
        await repository.save(
          latest.copyWith(
            explanationNote: note.trim().isEmpty ? null : note.trim(),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        showAppToast(
          context,
          context.l10n.errorMessage(error),
          tone: AppTone.hint,
        );
      }
    }
  }

  Future<void> _addImage(MistakeEntry entry) async {
    if (_imageBusy) return;
    setState(() => _imageBusy = true);
    final picker = ref.read(mistakeAttachmentPickerProvider);
    final images = ref.read(problemImageStoreProvider);
    final repository = ref.read(mistakeRepositoryProvider);
    try {
      final bytes = await picker();
      if (bytes == null || !mounted) return;
      final path = await images.save(bytes);
      final latest = await repository.getById(entry.id);
      if (latest != null) {
        await repository.save(
          latest.copyWith(
            explanationImagePaths: [...latest.explanationImagePaths, path],
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        showAppToast(
          context,
          context.l10n.errorMessage(error),
          tone: AppTone.hint,
        );
      }
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  void _navigate(String id, List<String> queue) =>
      context.replace(AppRoutes.mistake(id), extra: queue);

  @override
  Widget build(BuildContext context) {
    final record = ref.watch(mistakeByIdProvider(widget.mistakeId));
    final entry = record.value;
    if (entry == null) {
      return record.isLoading
          ? const LoadingView()
          : EmptyView(icon: AppIcons.box, title: context.l10n.mistakesNotFound);
    }
    final loaded = ref.watch(allMistakesProvider).value;
    final all = loaded ?? [entry];
    _queue ??= widget.mistakeIds;
    if (loaded != null) {
      _queue ??= all
          .where((e) => e.problem.subject == entry.problem.subject)
          .map((e) => e.id)
          .toList();
    }
    final available = all.map((e) => e.id).toSet();
    final queue = (_queue ?? [entry.id]).where(available.contains).toList();
    if (!queue.contains(entry.id)) queue.add(entry.id);
    final index = queue.indexOf(entry.id);
    final l10n = context.l10n;
    return PopScope(
      canPop: !_analysisOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _analysisOpen) setState(() => _analysisOpen = false);
      },
      child: AppMistakeCanvas(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide =
                  constraints.maxWidth >=
                  context.scaled(AppMistakeStyle.wideMinWidth);
              final toolbar = Row(
                children: [
                  AppMistakeIconButton(
                    label: l10n.commonBack,
                    back: true,
                    onPressed: () {
                      if (_analysisOpen) {
                        setState(() => _analysisOpen = false);
                        return;
                      }
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(AppRoutes.mistakeList);
                      }
                    },
                  ),
                  if (wide) const SizedBox(width: AppSpacing.xl),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppMistakeIconButton(
                          label: l10n.mistakesPrevious,
                          onPressed: index > 0
                              ? () => _navigate(queue[index - 1], queue)
                              : null,
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? AppSpacing.m : AppSpacing.xs,
                          ),
                          child: Text(
                            '${index + 1}/${queue.length}',
                            style: AppMistakeStyle.body(context),
                          ),
                        ),
                        AppMistakeIconButton(
                          label: l10n.mistakesNext,
                          next: true,
                          onPressed: index < queue.length - 1
                              ? () => _navigate(queue[index + 1], queue)
                              : null,
                        ),
                      ],
                    ),
                  ),
                  if (!wide)
                    AppMistakeButton(
                      label: l10n.mistakesInfo,
                      onPressed: () => showAppSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (context) => SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.8,
                          child: Consumer(
                            builder: (context, ref, _) => _info(
                              ref.watch(mistakeByIdProvider(entry.id)).value ??
                                  entry,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? AppMistakeStyle.horizontalPadding : AppSpacing.l,
                  AppSpacing.xl,
                  wide ? AppMistakeStyle.horizontalPadding : AppSpacing.l,
                  wide ? AppSpacing.xxl : AppSpacing.l,
                ),
                child: Column(
                  children: [
                    toolbar,
                    const SizedBox(height: AppSpacing.s),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (wide) ...[
                            SizedBox(
                              width: context.scaled(AppMistakeStyle.infoWidth),
                              child: _info(entry),
                            ),
                            const SizedBox(width: AppSpacing.l),
                          ],
                          Expanded(
                            child: Column(
                              children: [
                                Expanded(child: _question(entry)),
                                const SizedBox(height: AppSpacing.l),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: AppSpacing.l,
                                  runSpacing: AppSpacing.s,
                                  children: [
                                    AppMistakeButton(
                                      label: _analysisOpen
                                          ? l10n.mistakesCloseAnalysis
                                          : l10n.mistakesViewAnalysis,
                                      primary: !_analysisOpen,
                                      onPressed: () => setState(
                                        () => _analysisOpen = !_analysisOpen,
                                      ),
                                    ),
                                    AppMistakeButton(
                                      label: l10n.mistakesTransfer,
                                      onPressed:
                                          entry.primaryKnowledgePoint.isEmpty
                                          ? null
                                          : () {
                                              final skill = ref
                                                  .read(skillCatalogProvider)
                                                  .value
                                                  ?.byId(
                                                    entry.focusSkill ?? '',
                                                  );
                                              if (skill != null) {
                                                unawaited(
                                                  startSkillPractice(
                                                    context,
                                                    ref,
                                                    skill,
                                                  ),
                                                );
                                              } else {
                                                unawaited(
                                                  startKpPractice(
                                                    context,
                                                    ref,
                                                    entry.primaryKnowledgePoint,
                                                  ),
                                                );
                                              }
                                            },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _question(MistakeEntry entry) => AppMistakePanel(
    child: LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: AppMistakePanel(
                inset: true,
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TagChip(
                        label: context.l10n.problemTypeLabel(
                          entry.problem.type,
                        ),
                        tone: AppTone.brand,
                        subtle: true,
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      ProblemView(
                        problem: entry.problem,
                        showImage: true,
                        showOptions: false,
                        style: AppMistakeStyle.question(context),
                      ),
                      for (final option in entry.problem.options)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xl),
                          child: MathText(
                            '${option.key.toUpperCase()}.  ${option.text}',
                            style: AppMistakeStyle.question(context),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_analysisOpen)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height:
                  (constraints.maxHeight * (1 - AppMistakeStyle.sheetTopShare))
                      .clamp(
                        AppMistakeStyle.sheetMinimumHeight.clamp(
                          0,
                          constraints.maxHeight,
                        ),
                        constraints.maxHeight,
                      ),
              child: _MistakeAnalysisPanel(
                key: ValueKey(entry.id),
                entry: entry,
                revealed: _revealed,
                imageBusy: _imageBusy,
                onClose: () => setState(() => _analysisOpen = false),
                onReveal: () => setState(() => _revealed = true),
                onEdit: () => _editNote(entry),
                onAddImage: () => _addImage(entry),
                onRemoveImage: (path) => _removeImage(entry, path),
                onRedo: () => _redo(entry),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _info(MistakeEntry entry) => Consumer(
    builder: (context, ref, _) {
      final l10n = context.l10n;
      final catalog = ref.watch(knowledgeCatalogProvider).value;
      final now = ref.read(clockProvider).now();
      final chapters = entry.knowledgePointIds
          .map((id) => catalog?.byId(id)?.chapter)
          .whereType<String>()
          .toSet();
      Widget field(String label, Widget value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppMistakeStyle.label(context)),
          const SizedBox(height: AppSpacing.xs),
          value,
        ],
      );
      return AppMistakePanel(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.mistakesInfo,
                      style: AppMistakeStyle.body(context),
                    ),
                  ),
                  AppMenuButton<_EditAction>(
                    tooltip: l10n.mistakesEdit,
                    items: [
                      AppMenuItem(
                        value: _EditAction.redo,
                        label: l10n.mistakesRedo,
                        icon: AppIcons.learn,
                      ),
                      AppMenuItem(
                        value: _EditAction.mastery,
                        label: entry.isActive
                            ? l10n.mistakesMarkMastered
                            : l10n.mistakesUnmarkMastered,
                        icon: AppIcons.doneAll,
                      ),
                      AppMenuItem(
                        value: _EditAction.delete,
                        label: l10n.commonDelete,
                        icon: AppIcons.delete,
                      ),
                    ],
                    onSelected: (action) {
                      switch (action) {
                        case _EditAction.redo:
                          unawaited(_redo(entry));
                        case _EditAction.mastery:
                          unawaited(_toggleMastered(entry));
                        case _EditAction.delete:
                          unawaited(_delete(entry));
                      }
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          '${AppMistakeStyle.assetRoot}imgIconWriting.png',
                          width: AppIconSizes.s,
                          height: AppIconSizes.s,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          l10n.mistakesEdit,
                          style: AppMistakeStyle.label(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.m),
                child: Image.asset(
                  '${AppMistakeStyle.assetRoot}imgLine4.png',
                  width: AppMistakeStyle.infoWidth - AppSpacing.xxl,
                  height: AppSizes.borderThin,
                  excludeFromSemantics: true,
                ),
              ),
              Wrap(
                spacing: AppSpacing.s,
                runSpacing: AppSpacing.s,
                children: [
                  Text(
                    l10n.shortDate(entry.createdAt),
                    style: AppMistakeStyle.label(context),
                  ),
                  TagChip(
                    label: entry.needsEnrichment
                        ? l10n.mistakesPendingAnswer
                        : entry.isActive
                        ? l10n.mistakesUnmastered
                        : l10n.mistakesStatusMastered,
                    tone: entry.isActive ? AppTone.hint : AppTone.success,
                    subtle: true,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.m),
              field(
                l10n.mistakesSource,
                Text(switch (entry.source) {
                  MistakeSource.tutor => l10n.mistakesSourceTutor,
                  MistakeSource.manual => l10n.mistakesSourceManual,
                  MistakeSource.grading => l10n.mistakesSourceGrading,
                  MistakeSource.practice => l10n.mistakesSourcePractice,
                  MistakeSource.classroom => l10n.mistakesSourceClassroom,
                }, style: AppMistakeStyle.body(context)),
              ),
              if (chapters.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.m),
                field(
                  l10n.mistakesChapter,
                  Text(
                    chapters.join(' · '),
                    style: AppMistakeStyle.body(context),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.m),
              field(
                l10n.mistakesKnowledge,
                Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: [
                    for (final id in entry.knowledgePointIds)
                      AppButton.text(
                        label: '# ${catalog?.nameOf(id) ?? id}',
                        onPressed: () => context.push(AppRoutes.practiceKp(id)),
                        size: AppButtonSize.small,
                      ),
                    if (entry.knowledgePointIds.isEmpty)
                      Text(
                        l10n.mistakesNoKnowledge,
                        style: AppMistakeStyle.body(context),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              field(
                l10n.mistakesCause,
                AppMenuButton<ErrorCause>(
                  tooltip: l10n.mistakesChangeCause,
                  items: [
                    for (final cause in ErrorCause.values)
                      AppMenuItem(
                        value: cause,
                        label: l10n.errorCauseLabel(cause),
                      ),
                  ],
                  onSelected: (cause) => ref
                      .read(mistakeRepositoryProvider)
                      .save(entry.copyWith(errorCause: cause)),
                  child: TagChip(
                    label: entry.errorCause == null
                        ? l10n.mistakesSetCause
                        : l10n.errorCauseLabel(entry.errorCause!),
                    tone: AppTone.corrective,
                    subtle: true,
                    icon: AppIcons.edit,
                  ),
                ),
              ),
              if (entry.diagnosis?.trim().isNotEmpty == true) ...[
                const SizedBox(height: AppSpacing.m),
                _DiagnosisSection(entry: entry),
              ],
              // 讲完时的点评常写着原题答案：和参考答案、原稿同一个揭开条件
              if (_revealed && entry.tutorRecap?.trim().isNotEmpty == true) ...[
                const SizedBox(height: AppSpacing.m),
                _RecapSection(recap: entry.tutorRecap!.trim()),
              ],
              // 还没有答案的题进不了复习队列，已掌握的上面的标签已经写了：都不显示复习时间
              if (entry.canReview) ...[
                const SizedBox(height: AppSpacing.m),
                field(
                  l10n.mistakesNextReview,
                  Text(
                    l10n.dueLabel(entry.review.dueAt, now),
                    style: AppMistakeStyle.body(context),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _DiagnosisSection extends ConsumerWidget {
  const _DiagnosisSection({required this.entry});
  final MistakeEntry entry;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skill = ref
        .watch(skillCatalogProvider)
        .value
        ?.byId(entry.focusSkill ?? '');
    return AppCard(
      backgroundColor: AppMistakeStyle.paper,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.mistakesDiagnosisLabel,
            style: AppMistakeStyle.label(context),
          ),
          const SizedBox(height: AppSpacing.s),
          MathText(
            entry.diagnosis!.trim(),
            style: AppMistakeStyle.body(context),
          ),
          const SizedBox(height: AppSpacing.s),
          AiBadge(label: context.l10n.aiGeneratedLabel),
          if (skill != null) ...[
            const SizedBox(height: AppSpacing.m),
            AppButton.text(
              label: context.l10n.mistakesPracticeMisconception,
              onPressed: () => startSkillPractice(context, ref, skill),
            ),
          ],
        ],
      ),
    );
  }
}

/// 讲完时 AI 写的那段收尾的话（docs/product/features/mistakes.md「讲完时的点评」）：和误解卡同样式，只读。
class _RecapSection extends StatelessWidget {
  const _RecapSection({required this.recap});
  final String recap;
  @override
  Widget build(BuildContext context) => AppCard(
    backgroundColor: AppMistakeStyle.paper,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.mistakesRecapLabel,
          style: AppMistakeStyle.label(context),
        ),
        const SizedBox(height: AppSpacing.s),
        MathText(recap, style: AppMistakeStyle.body(context)),
        const SizedBox(height: AppSpacing.s),
        AiBadge(label: context.l10n.aiGeneratedLabel),
      ],
    ),
  );
}

class _MasterySection extends StatelessWidget {
  const _MasterySection({required this.entry});
  final MistakeEntry entry;
  @override
  Widget build(BuildContext context) {
    final total = const ReviewScheduler().intervals.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${context.l10n.mistakesMastery} · ${!entry.isActive ? context.l10n.mistakesStatusMastered : context.l10n.mistakesMasteryStep(entry.review.level, total)}',
          style: AppMistakeStyle.body(context),
        ),
        const SizedBox(height: AppSpacing.s),
        MasteryMeter(
          steps: total,
          filled: entry.review.level,
          mastered: !entry.isActive,
          semanticsLabel: context.l10n.mistakesMastery,
        ),
      ],
    );
  }
}

class MistakeDetailPage extends StatelessWidget {
  const MistakeDetailPage({
    super.key,
    required this.mistakeId,
    this.mistakeIds,
  });
  final String mistakeId;
  final List<String>? mistakeIds;
  @override
  Widget build(BuildContext context) => AppLightScope(
    child: AppScaffold(
      showHeader: false,
      body: MistakeDetailView(
        mistakeId: mistakeId,
        mistakeIds: mistakeIds,
        onDeleted: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(AppRoutes.mistakeList);
          }
        },
      ),
    ),
  );
}
