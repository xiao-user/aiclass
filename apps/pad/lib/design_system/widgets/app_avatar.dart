import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../hub/hub_block_scope.dart';
import '../tokens.dart';

/// 学生头像：优先使用插画，首字和人形作为没有图片时的兜底。
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    this.initial,
    this.image,
    this.size = AppSizes.avatar,
  });

  final String? initial;
  final ImageProvider? image;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final foreground = context.hubHighlighted
        ? HubPalette.onHub
        : scheme.primary;
    final background = context.hubHighlighted
        ? HubPalette.glassStrong
        : scheme.primaryContainer;
    return FAvatar.raw(
      size: size,
      style: FAvatarStyleDelta.delta(
        backgroundColor: background,
        foregroundColor: foreground,
        textStyle: TextStyleDelta.value(
          context.textStyles.titleLarge!.copyWith(color: foreground),
        ),
      ),
      child: image != null
          ? ExcludeSemantics(
              child: ClipOval(
                child: Image(
                  image: ResizeImage.resizeIfNeeded(
                    (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
                    null,
                    image!,
                  ),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                ),
              ),
            )
          : initial == null || initial!.isEmpty
          ? Icon(AppIcons.me, color: foreground)
          : Text(initial!),
    );
  }
}

/// 头像选择：显示实际头像，选中以品牌色圆形轮廓表示。
class AppAvatarChoice extends StatelessWidget {
  const AppAvatarChoice({
    super.key,
    required this.image,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final ImageProvider image;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FTappable.static(
    semanticsLabel: label,
    selected: selected,
    selectable: true,
    excludeSemantics: true,
    onPress: onPressed,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: CircleBorder(
            side: BorderSide(
              color: selected ? context.colors.primary : AppColors.transparent,
              width: AppSizes.borderStrong,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: AppAvatar(image: image),
        ),
      ),
    ),
  );
}
