import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/design_system.dart';
import '../data/problem_image_store.dart';
import '../domain/problem.dart';

/// 题目展示：题干（含公式）、选项、可选的题目原图。错题本、复习、讲题、确认页共用。
class ProblemView extends StatelessWidget {
  const ProblemView({
    super.key,
    required this.problem,
    this.showImage = false,
    this.maxLines,
    this.style,
  });

  final Problem problem;
  final bool showImage;

  /// 列表卡片中只显示前几行。
  final int? maxLines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final textStyle = style ?? context.textStyles.bodyLarge;
    final path = problem.imagePath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showImage && path != null) ...[
          ProblemImage(relativePath: path, maxHeight: 220),
          const SizedBox(height: AppSpacing.m),
        ],
        MathText(problem.stem, style: textStyle, maxLines: maxLines),
        if (maxLines == null)
          for (final option in problem.options)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s),
              child: MathText(
                '${option.key.toUpperCase()}. ${option.text}',
                style: textStyle,
              ),
            ),
      ],
    );
  }
}

/// 按相对路径显示本地保存的题目图片。
class ProblemImage extends ConsumerWidget {
  const ProblemImage({super.key, required this.relativePath, this.maxHeight});

  final String relativePath;
  final double? maxHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final directory = ref.watch(documentsDirectoryProvider).value;
    if (directory == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: AppRadii.control,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight ?? double.infinity),
        child: Image.file(
          File('${directory.path}/$relativePath'),
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}
