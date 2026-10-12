import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../domain/capture_models.dart';

/// 整页图片 + 每道题的半透明框（拍题讲题页的左边，capture.md「拍题讲题页」）。
///
/// 框的左上角标出题号；选中的框加粗加深，其余较浅；点框 = 选中这道题，和点题号条一样。
/// 没有位置的题（没有框）只能从题号条选。可以双指放大看小字。
class PageRegionsView extends StatelessWidget {
  const PageRegionsView({
    super.key,
    required this.bytes,
    required this.size,
    required this.problems,
    required this.names,
    required this.selected,
    required this.onSelect,
    required this.semanticLabel,
  });

  final Uint8List bytes;

  /// 图片的像素大小：按它的宽高比摆放，框的位置是相对它的 0～1。
  final Size size;
  final List<RecognizedProblem> problems;

  /// 每道题的名字（"第 5 题"），读屏读它。和 [problems] 一一对应。
  final List<String> names;
  final int? selected;
  final ValueChanged<int> onSelect;

  /// 整张图的读屏文字。
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final brand = context.tone(AppTone.brand);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Semantics(
        container: true,
        label: semanticLabel,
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
                        child: ExcludeSemantics(
                          child: Image.memory(
                            bytes,
                            fit: BoxFit.fill,
                            gaplessPlayback: true,
                          ),
                        ),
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
                              selected: i == selected,
                              label: names[i],
                              child: GestureDetector(
                                onTap: () => onSelect(i),
                                child: AnimatedContainer(
                                  duration: context.motion(AppMotion.fast),
                                  curve: AppMotion.standard,
                                  decoration: ShapeDecoration(
                                    color: brand.container.withValues(
                                      alpha: i == selected ? 0.45 : 0.18,
                                    ),
                                    // 框住题目区域的线是这个控件的本意，不是装饰描边
                                    shape: AppShapes.of(
                                      AppRadii.control,
                                      side: BorderSide(
                                        color: brand.accent,
                                        width: i == selected ? 3 : 2,
                                      ),
                                    ),
                                  ),
                                  child: Align(
                                    alignment: Alignment.topLeft,
                                    child: _Badge(
                                      text: problems[i].label ?? '${i + 1}',
                                      selected: i == selected,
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
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.selected});

  final String text;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final brand = context.tone(AppTone.brand);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: selected ? brand.solid : brand.container,
        shape: AppShapes.control,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s,
          vertical: AppSpacing.xs,
        ),
        child: Text(
          text,
          style: context.textStyles.labelLarge?.copyWith(
            color: selected ? brand.onSolid : brand.onContainer,
          ),
        ),
      ),
    );
  }
}
