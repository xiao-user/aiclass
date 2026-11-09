import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../hub/art_slot.dart';
import '../tokens.dart';

abstract final class AppDialogMetrics {
  static String get companionAsset => ArtSlots.dialogCompanion.assetPath;
  static const companionSize = 176.0;
  static const compactCompanionSize = 96.0;
  static const shoulderHeight = 24.0;
  static const cornerRadius = 40.0;
  static const compactHeight = 420.0;
  static const shoulderSplit = 0.56;
}

class AppDialogShape extends ShapeBorder {
  const AppDialogShape();

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final radius = math.min(
      AppDialogMetrics.cornerRadius,
      math.min(rect.width / 8, rect.height / 3),
    );
    final step = math.min(AppDialogMetrics.shoulderHeight, rect.height / 5);
    final shoulder = rect.left + rect.width * AppDialogMetrics.shoulderSplit;
    return Path()
      ..moveTo(rect.left + radius, rect.top)
      ..lineTo(shoulder, rect.top)
      ..cubicTo(
        shoulder + radius,
        rect.top,
        shoulder + radius,
        rect.top + step,
        shoulder + radius * 2,
        rect.top + step,
      )
      ..lineTo(rect.right - radius, rect.top + step)
      ..cubicTo(
        rect.right - radius * 0.3,
        rect.top + step,
        rect.right,
        rect.top + step + radius * 0.3,
        rect.right,
        rect.top + step + radius,
      )
      ..lineTo(rect.right, rect.bottom - radius)
      ..cubicTo(
        rect.right,
        rect.bottom - radius * 0.3,
        rect.right - radius * 0.3,
        rect.bottom,
        rect.right - radius,
        rect.bottom,
      )
      ..lineTo(rect.left + radius, rect.bottom)
      ..cubicTo(
        rect.left + radius * 0.3,
        rect.bottom,
        rect.left,
        rect.bottom - radius * 0.3,
        rect.left,
        rect.bottom - radius,
      )
      ..lineTo(rect.left, rect.top + radius)
      ..cubicTo(
        rect.left,
        rect.top + radius * 0.3,
        rect.left + radius * 0.3,
        rect.top,
        rect.left + radius,
        rect.top,
      )
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}
}

class AppDialogFrame extends StatelessWidget {
  const AppDialogFrame({
    super.key,
    required this.child,
    this.header,
    this.illustration,
  });

  final Widget child;
  final Widget? header;
  final Widget? illustration;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxHeight < AppDialogMetrics.compactHeight;
      final mascot = compact
          ? AppDialogMetrics.compactCompanionSize
          : AppDialogMetrics.companionSize;
      final headroom = mascot - AppDialogMetrics.shoulderHeight * 2;
      final padding = constraints.maxWidth < AppSizes.dialogNarrow
          ? AppSpacing.xl
          : AppSpacing.xxl;
      return Stack(
        children: [
          Positioned(
            right: AppSpacing.l,
            top: headroom - AppSpacing.s,
            width: mascot + AppSpacing.xl,
            height: AppDialogMetrics.shoulderHeight * 3,
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: context.appColors.brandFill,
                  shape: AppShapes.panel,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: headroom),
            child: DecoratedBox(
              key: const ValueKey('app-dialog-surface'),
              decoration: ShapeDecoration(
                color: context.appColors.block,
                shape: const AppDialogShape(),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  padding,
                  AppDialogMetrics.shoulderHeight +
                      (compact ? AppSpacing.xl : AppSpacing.xxxl),
                  padding,
                  padding,
                ),
                child: child,
              ),
            ),
          ),
          Positioned(
            right: AppSpacing.xl,
            top: 0,
            width: mascot,
            height: mascot,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child:
                    illustration ??
                    Image.asset(
                      AppDialogMetrics.companionAsset,
                      fit: BoxFit.contain,
                      cacheWidth:
                          (mascot * MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                    ),
              ),
            ),
          ),
          if (header != null)
            Positioned(
              top: headroom - AppSpacing.xl,
              left: padding,
              right: mascot + AppSpacing.xxl,
              child: header!,
            ),
        ],
      );
    },
  );
}

class AppDialogActions extends StatelessWidget {
  const AppDialogActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final row =
          constraints.maxWidth >=
          context.scaled(AppSizes.buttonMinWidth * 2) * children.length +
              AppSpacing.m * (children.length - 1);
      if (row) {
        return Row(
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0) const SizedBox(width: AppSpacing.m),
              Expanded(child: children[index]),
            ],
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0) const SizedBox(height: AppSpacing.s),
            children[index],
          ],
        ],
      );
    },
  );
}
