import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../domain/capture_models.dart';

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

  final Size size;
  final List<RecognizedProblem> problems;

  final List<String> names;
  final int? selected;
  final ValueChanged<int> onSelect;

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
