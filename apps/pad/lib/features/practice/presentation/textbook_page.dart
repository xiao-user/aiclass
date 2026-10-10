import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/textbook_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/textbook.dart';
import '../../learning/learning.dart';

/// 按教材目录看（功能区页面）：版本 → 册 → 章 → 节 → 知识点，点知识点进知识点页。
///
/// 数据是人教版目录的草稿（docs/tech/textbook-catalog.md）：目录没有全部核对、章节对应的知识点
/// 没有教研批准，所以顶部常驻一条说明，每一册标明有没有对照过出版社的目录。
class TextbookPage extends ConsumerStatefulWidget {
  const TextbookPage({super.key});

  @override
  ConsumerState<TextbookPage> createState() => _TextbookPageState();
}

class _TextbookPageState extends ConsumerState<TextbookPage> {
  /// 默认新版：学生用的多半是新书；两种的章节不一样，对照手里的书自己选。
  TextbookVersion _version = TextbookVersion.revised;

  /// 选中的册；没选过就是学生所在年级的上册。
  ({Grade grade, bool upper})? _picked;

  ({Grade grade, bool upper}) get _volumeKey =>
      _picked ??
      (
        grade: ref.read(currentProfileProvider)?.grade ?? Grade.grade7,
        upper: true,
      );

  @override
  void initState() {
    super.initState();
    _track();
  }

  void _track() => ref.read(analyticsProvider).track('textbook_view', {
    'edition': _version.id,
    'volume': '${_volumeKey.grade.name}${_volumeKey.upper ? 'a' : 'b'}',
  });

  void _pickVersion(TextbookVersion version) {
    if (version == _version) return;
    setState(() => _version = version);
    _track();
  }

  void _pickVolume(Grade grade, bool upper) {
    final key = _volumeKey;
    if (key.grade == grade && key.upper == upper) return;
    setState(() => _picked = (grade: grade, upper: upper));
    _track();
  }

  void _openKp(String kpId) {
    ref.read(analyticsProvider).track('textbook_kp_tap', {'kp_id': kpId});
    context.push(AppRoutes.practiceKp(kpId));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final catalog = ref.watch(textbookCatalogProvider);
    final profile = ref.watch(currentProfileProvider);
    final key = _picked ?? (grade: profile?.grade ?? Grade.grade7, upper: true);

    return AppScaffold(
      title: Text(l10n.textbookTitle),
      body: catalog.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(
          message: l10n.errorMessage(error),
          retryLabel: l10n.commonRetry,
          onRetry: () => ref.invalidate(textbookCatalogProvider),
        ),
        data: (catalog) {
          final volume = catalog
              .book(_version)
              ?.volume(key.grade, upper: key.upper);
          return SingleChildScrollView(
            child: PageBody(
              maxWidth: AppSizes.contentMedium,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 目录是草稿：这条一直在，不能关
                  AppCallout(
                    tone: AppTone.hint,
                    message: l10n.textbookDraftNotice,
                  ),
                  if (profile != null &&
                      profile.textbook != TextbookEdition.pep) ...[
                    const SizedBox(height: AppSpacing.s),
                    AppCallout(
                      icon: AppIcons.textbook,
                      message: l10n.textbookOnlyPep,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.l),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppSegmented<TextbookVersion>(
                      segments: [
                        AppSegment(
                          value: TextbookVersion.legacy,
                          label: l10n.textbookVersionLegacy,
                        ),
                        AppSegment(
                          value: TextbookVersion.revised,
                          label: l10n.textbookVersionRevised,
                        ),
                      ],
                      selected: _version,
                      onChanged: _pickVersion,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  Wrap(
                    spacing: AppSpacing.s,
                    runSpacing: AppSpacing.s,
                    children: [
                      for (final grade in Grade.values)
                        for (final upper in const [true, false])
                          AppChip(
                            label: _volumeLabel(l10n, grade, upper),
                            selected: key.grade == grade && key.upper == upper,
                            onPressed: () => _pickVolume(grade, upper),
                          ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.m),
                  if (volume != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TagChip(
                        label: volume.verified
                            ? l10n.textbookVolumeVerified
                            : l10n.textbookVolumeUnverified,
                        icon: volume.verified
                            ? AppIcons.success
                            : AppIcons.hint,
                        tone: volume.verified ? AppTone.success : AppTone.hint,
                      ),
                    ),
                  if (volume == null || volume.chapters.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Text(
                        l10n.textbookEmptyVolume,
                        style: context.textStyles.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    for (final chapter in volume.chapters) ...[
                      const SizedBox(height: AppSpacing.l),
                      _ChapterCard(chapter: chapter, onKpTap: _openKp),
                    ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static String _volumeLabel(AppLocalizations l10n, Grade grade, bool upper) =>
      '${l10n.gradeLabel(grade)}${upper ? l10n.practiceTermUp : l10n.practiceTermDown}';
}

/// 一章：标题、整章涉及的知识点、每一节（编号 + 标题，右边是它涉及的知识点）。
class _ChapterCard extends StatelessWidget {
  const _ChapterCard({required this.chapter, required this.onKpTap});

  final TextbookChapter chapter;
  final ValueChanged<String> onKpTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      padding: AppInsets.cardRoomy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.textbookChapterTitle(chapter.no, chapter.name),
            style: context.textStyles.titleLarge,
          ),
          if (chapter.kpIds.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s),
            Text(
              l10n.textbookChapterKps,
              style: context.textStyles.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            _KpChips(ids: chapter.kpIds, onTap: onKpTap),
          ],
          for (final section in chapter.sections) ...[
            const SizedBox(height: AppSpacing.m),
            const AppDivider(),
            const SizedBox(height: AppSpacing.m),
            _SectionRow(section: section, onKpTap: onKpTap),
          ],
        ],
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  const _SectionRow({required this.section, required this.onKpTap});

  final TextbookSection section;
  final ValueChanged<String> onKpTap;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      context.l10n.textbookSectionTitle(section.no, section.name),
      style: context.textStyles.bodyLarge,
    );
    final chips = _KpChips(ids: section.kpIds, onTap: onKpTap);
    // 宽的窗口：标题在左、知识点在右；窄的窗口上下排
    if (context.windowSize.isCompact || section.kpIds.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          if (section.kpIds.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            chips,
          ],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: title),
        const SizedBox(width: AppSpacing.m),
        Expanded(
          flex: 2,
          child: Align(alignment: AlignmentDirectional.topEnd, child: chips),
        ),
      ],
    );
  }
}

/// 一排知识点：每个是一个胶囊，点一下进这个知识点的页面。
class _KpChips extends ConsumerWidget {
  const _KpChips({required this.ids, required this.onTap});

  final List<String> ids;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nameOf = ref.watch(kpNameProvider);
    return Wrap(
      spacing: AppSpacing.s,
      runSpacing: AppSpacing.s,
      children: [
        for (final id in ids)
          AppChip(
            label: nameOf(id),
            icon: AppIcons.knowledge,
            onPressed: () => onTap(id),
          ),
      ],
    );
  }
}
