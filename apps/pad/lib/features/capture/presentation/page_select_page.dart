import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../domain/capture_models.dart';
import 'capture_flow_controller.dart';

/// 选题页（整页模式）：整页上框出切好的每道题，点框或点列表选一道（capture.md「整页拍题流程」）。
class PageSelectPage extends ConsumerStatefulWidget {
  const PageSelectPage({super.key});

  @override
  ConsumerState<PageSelectPage> createState() => _PageSelectPageState();
}

class _PageSelectPageState extends ConsumerState<PageSelectPage> {
  int? _choosing;

  Future<void> _choose(int index) async {
    if (_choosing != null) return;
    setState(() => _choosing = index);
    await ref.read(captureFlowProvider.notifier).choose(index);
    if (!mounted) return;
    setState(() => _choosing = null);
    await context.push(AppRoutes.confirm);
  }

  void _recropAsSingle() {
    ref.read(captureFlowProvider.notifier).recropAsSingle();
    // 框题页还在下面：返回后它按单题模式显示同一张照片
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(captureFlowProvider);
    final bytes = state.pageBytes;
    final size = _pageSize(state);
    if (bytes == null || size == null || state.recognized.isEmpty) {
      return AppScaffold(
        body: EmptyView(
          icon: AppIcons.recognizeFailed,
          title: l10n.errorRecognitionFailed,
          actionLabel: l10n.cropRetake,
          onAction: () => context.go(AppRoutes.capture),
        ),
      );
    }
    final wide = context.windowSize.atLeastExpanded;

    final page = _PageWithRegions(
      bytes: bytes,
      size: size,
      problems: state.recognized,
      highlighted: _choosing,
      onTap: _choose,
    );
    final list = ListView(
      padding: EdgeInsets.zero,
      children: [
        Text(
          l10n.pickHint,
          style: context.textStyles.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        for (var i = 0; i < state.recognized.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: ChoiceTile(
              leading: TagChip(
                label: _label(context, state.recognized[i], i),
                tone: AppTone.brand,
              ),
              title: MathText(state.recognized[i].problem.stem, maxLines: 2),
              selected: i == _choosing,
              onTap: _choosing == null ? () => _choose(i) : null,
            ),
          ),
      ],
    );

    return AppScaffold(
      title: Text(l10n.pickTitle),
      body: PageBody(
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: page),
                  const SizedBox(width: AppSpacing.xl),
                  Expanded(flex: 2, child: list),
                ],
              )
            : Column(
                children: [
                  Expanded(flex: 3, child: page),
                  const SizedBox(height: AppSpacing.l),
                  Expanded(flex: 2, child: list),
                ],
              ),
      ),
      bottomBar: AppActionBar(
        actions: [
          AppButton.text(
            onPressed: _choosing == null ? _recropAsSingle : null,
            icon: AppIcons.crop,
            label: l10n.pickRecropSingle,
          ),
        ],
      ),
    );
  }

  static Size? _pageSize(CaptureFlowState state) {
    final page = state.page;
    if (page != null) {
      return Size(page.width.toDouble(), page.height.toDouble());
    }
    final processed = state.processed;
    if (processed != null) {
      return Size(processed.width.toDouble(), processed.height.toDouble());
    }
    return null;
  }
}

String _label(BuildContext context, RecognizedProblem problem, int index) {
  final label = problem.label;
  return label == null
      ? context.l10n.pickQuestionUnnumbered(index + 1)
      : context.l10n.pickQuestionLabel(label);
}

/// 整页图片 + 每道题的半透明框；框的左上角标出题号。可以双指放大看小字。
class _PageWithRegions extends StatelessWidget {
  const _PageWithRegions({
    required this.bytes,
    required this.size,
    required this.problems,
    required this.highlighted,
    required this.onTap,
  });

  final Uint8List bytes;
  final Size size;
  final List<RecognizedProblem> problems;
  final int? highlighted;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final brand = context.tone(AppTone.brand);
    return AppCard(
      padding: EdgeInsets.zero,
      child: InteractiveViewer(
        maxScale: 4,
        child: Center(
          child: AspectRatio(
            aspectRatio: size.width / size.height,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Image.memory(bytes, fit: BoxFit.fill),
                    ),
                    for (var i = 0; i < problems.length; i++)
                      if (problems[i].region case final region?)
                        Positioned(
                          left: region.left * w,
                          top: region.top * h,
                          width: region.width * w,
                          height: region.height * h,
                          child: Semantics(
                            button: true,
                            label: _label(context, problems[i], i),
                            child: GestureDetector(
                              onTap: () => onTap(i),
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: brand.container.withValues(
                                    alpha: i == highlighted ? 0.45 : 0.18,
                                  ),
                                  // 框住题目区域的线是这个控件的本意，不是装饰描边
                                  shape: AppShapes.of(
                                    AppRadii.control,
                                    side: BorderSide(
                                      color: brand.accent,
                                      width: i == highlighted ? 3 : 2,
                                    ),
                                  ),
                                ),
                                child: Align(
                                  alignment: Alignment.topLeft,
                                  child: _Badge(
                                    text: problems[i].label ?? '${i + 1}',
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final brand = context.tone(AppTone.brand);
    return DecoratedBox(
      decoration: ShapeDecoration(color: brand.solid, shape: AppShapes.control),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s,
          vertical: AppSpacing.xs,
        ),
        child: Text(
          text,
          style: context.textStyles.labelLarge?.copyWith(color: brand.onSolid),
        ),
      ),
    );
  }
}
