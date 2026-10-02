import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 学生头像：昵称的第一个字，品牌蓝浅底。没有昵称时显示人形图标。
class AppAvatar extends StatelessWidget {
  const AppAvatar({super.key, this.initial, this.size = AppSizes.avatar});

  final String? initial;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return FAvatar.raw(
      size: size,
      style: FAvatarStyleDelta.delta(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        textStyle: TextStyleDelta.value(
          context.textStyles.titleLarge!.copyWith(
            color: scheme.onPrimaryContainer,
          ),
        ),
      ),
      child: initial == null || initial!.isEmpty
          ? Icon(AppIcons.me, color: scheme.onPrimaryContainer)
          : Text(initial!),
    );
  }
}
