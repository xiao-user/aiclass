import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import '../circle/circle_source.dart';
import '../data/problem_image_store.dart';
import '../domain/problem.dart';
import '../domain/problem_text.dart';
import 'problem_table_view.dart';

/// 题目展示：题干（含公式）、配图、选项、可选的题目原图。错题本、复习、讲题共用。
///
/// 顺序和纸上一样：题干 → 图 → 选项。配图只在完整显示时出现（列表卡片里只显示前几行文字）。
class ProblemView extends StatelessWidget {
  const ProblemView({
    super.key,
    required this.problem,
    this.showImage = false,
    this.maxLines,
    this.style,
    this.showOptions = true,
  });

  final Problem problem;
  final bool showImage;

  /// false 时不显示选项：练习里选项是单独的、可以点的选项块。
  final bool showOptions;

  /// 列表卡片中只显示前几行。
  final int? maxLines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final textStyle = style ?? context.textStyles.bodyLarge;
    final path = problem.imagePath;
    return CircleSource(
      content: CircleContent(
        id: 'problem:${problem.id}',
        text:
            '${problem.stem}\n${problem.options.map((o) => '${o.key}. ${o.text}').join('\n')}',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showImage && path != null) ...[
            ProblemImage(relativePath: path, maxHeight: 220),
            const SizedBox(height: AppSpacing.m),
          ],
          if (maxLines == null)
            for (final block in splitProblemText(problem.stem))
              switch (block) {
                ProblemParagraphBlock(:final text) => MathText(
                  text,
                  style: textStyle,
                ),
                final ProblemTableBlock table => Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
                  child: ProblemTableView(table: table, style: textStyle),
                ),
              }
          else
            MathText(
              problemPreviewText(
                problem.stem,
                tablePlaceholder: context.l10n.problemTablePlaceholder,
              ),
              style: textStyle,
              maxLines: maxLines,
            ),
          if (maxLines == null) ...[
            if (problem.figures.isNotEmpty)
              ProblemFigures(figures: problem.figures),
            if (showOptions)
              for (final option in problem.options)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.s),
                  child: MathText(
                    '${option.key.toUpperCase()}. ${option.text}',
                    style: textStyle,
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

/// 题目配图（几何图、函数图等），一张或几张并排；放不下就换行。
class ProblemFigures extends StatelessWidget {
  const ProblemFigures({super.key, required this.figures});

  final List<ProblemFigure> figures;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.m),
      child: Wrap(
        spacing: AppSpacing.m,
        runSpacing: AppSpacing.m,
        children: [for (final figure in figures) _FigureTile(figure: figure)],
      ),
    );
  }
}

class _FigureTile extends StatelessWidget {
  const _FigureTile({required this.figure});

  final ProblemFigure figure;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final path = figure.localPath;
    if (path == null) {
      // 图没下载下来（网络断了之类）：说明一下，免得学生对着"如图"找不到图。
      // 网关讲题时凭地址自己取图，讲题不受影响
      return AppCallout(
        tone: AppTone.hint,
        icon: AppIcons.offline,
        message: l10n.problemFigureMissing,
      );
    }
    final caption = figure.caption;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 点一下放大（题目里的图字小、线细，docs/product/features/tutor.md「题目卡」）
        GestureDetector(
          onTap: () => _enlarge(context, path),
          child: Semantics(
            image: true,
            button: true,
            label: l10n.problemFigureLabel,
            hint: l10n.problemFigureEnlarge,
            child: ProblemImage(
              relativePath: path,
              minHeight: context.scaled(AppSizes.figureMinHeight),
              maxHeight: context.scaled(AppSizes.figureMaxHeight),
            ),
          ),
        ),
        if (caption != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(caption, style: context.textStyles.labelMedium),
          ),
      ],
    );
  }

  void _enlarge(BuildContext context, String path) {
    final l10n = context.l10n;
    unawaited(
      showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SizedBox(
          height: MediaQuery.sizeOf(context).height * _viewerHeightShare,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: _viewerMaxScale,
                  child: Center(child: ProblemImage(relativePath: path)),
                ),
              ),
              Positioned(
                top: AppSpacing.s,
                right: AppSpacing.s,
                child: AppIconButton(
                  tooltip: l10n.commonClose,
                  icon: AppIcons.close,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 放大查看时，面板占窗口高度的比例；最多放大几倍。
  static const _viewerHeightShare = 0.85;
  static const _viewerMaxScale = 5.0;
}

/// 按相对路径显示本地保存的题目图片。
class ProblemImage extends ConsumerWidget {
  const ProblemImage({
    super.key,
    required this.relativePath,
    this.minHeight,
    this.maxHeight,
  });

  final String relativePath;

  /// 图太小时放大到这个高度（保持比例）；不填就按原尺寸。
  final double? minHeight;
  final double? maxHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final directory = ref.watch(documentsDirectoryProvider).value;
    if (directory == null) return const SizedBox.shrink();
    return ClipRSuperellipse(
      borderRadius: AppRadii.control,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: minHeight ?? 0,
          maxHeight: maxHeight ?? double.infinity,
        ),
        child: Image.file(
          File('${directory.path}/$relativePath'),
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}
