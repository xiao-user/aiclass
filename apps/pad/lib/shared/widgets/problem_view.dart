import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import '../circle/circle_source.dart';
import '../data/problem_image_store.dart';
import '../domain/problem.dart';
import '../domain/problem_text.dart';
import 'problem_table_view.dart';

class ProblemView extends StatelessWidget {
  const ProblemView({
    super.key,
    required this.problem,
    this.showImage = false,
    this.maxLines,
    this.style,
    this.showOptions = true,
    this.marks,
  });

  final Problem problem;
  final bool showImage;

  final List<({String quote, String? option})>? marks;

  final bool showOptions;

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
                ProblemParagraphBlock(:final text) => _text(
                  text,
                  textStyle,
                  marks == null ? null : _rangesIn(text, null, offset: 0),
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
                  child: _text(
                    '${_optionLabel(option)}${option.text}',
                    textStyle,
                    marks == null
                        ? null
                        : _rangesIn(
                            option.text,
                            option.key,
                            offset: _optionLabel(option).length,
                          ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

extension on ProblemView {
  static String _label(ProblemOption option) => '${option.key.toUpperCase()}. ';

  String _optionLabel(ProblemOption option) => _label(option);

  List<TextRange> _rangesIn(
    String text,
    String? option, {
    required int offset,
  }) {
    final out = <TextRange>[];
    for (final mark in marks ?? const <({String quote, String? option})>[]) {
      final wanted = mark.option?.toLowerCase();
      if (wanted != option?.toLowerCase()) continue;
      final at = text.indexOf(mark.quote);
      if (at < 0 || mark.quote.isEmpty) continue;
      final range = TextRange(
        start: offset + at,
        end: offset + at + mark.quote.length,
      );
      if (!out.contains(range)) out.add(range);
    }
    return out;
  }

  Widget _text(String text, TextStyle? style, List<TextRange>? ranges) {
    if (ranges == null) return MathText(text, style: style);
    return _RevealWhenMarked(
      signature: ranges.isEmpty ? null : ranges.join(','),
      child: AppMarkedText(text, style: style, marks: ranges),
    );
  }
}

class _RevealWhenMarked extends StatefulWidget {
  const _RevealWhenMarked({required this.signature, required this.child});

  final String? signature;
  final Widget child;

  @override
  State<_RevealWhenMarked> createState() => _RevealWhenMarkedState();
}

class _RevealWhenMarkedState extends State<_RevealWhenMarked> {
  @override
  void initState() {
    super.initState();
    if (widget.signature != null) _scheduleReveal();
  }

  @override
  void didUpdateWidget(_RevealWhenMarked old) {
    super.didUpdateWidget(old);
    if (widget.signature != null && widget.signature != old.signature) {
      _scheduleReveal();
    }
  }

  void _scheduleReveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final duration = context.motion(AppMotion.normal);
      final box = context.findRenderObject();
      final position = Scrollable.maybeOf(context)?.position;
      if (box == null || position == null || !box.attached) return;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return;
      final top = viewport.getOffsetToReveal(box, 0).offset;
      final bottom = viewport.getOffsetToReveal(box, 1).offset;
      final now = position.pixels;
      if (now >= bottom - 0.5 && now <= top + 0.5) return;
      final target = (now > top ? top : bottom).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (duration == Duration.zero) {
        position.jumpTo(target);
      } else {
        unawaited(
          position.animateTo(
            target,
            duration: duration,
            curve: AppMotion.standard,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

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

  static const _viewerHeightShare = 0.85;
  static const _viewerMaxScale = 5.0;
}

class ProblemImage extends ConsumerWidget {
  const ProblemImage({
    super.key,
    required this.relativePath,
    this.minHeight,
    this.maxHeight,
  });

  final String relativePath;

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
