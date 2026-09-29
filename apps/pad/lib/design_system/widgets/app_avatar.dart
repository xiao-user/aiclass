import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 学生头像：昵称的第一个字，品牌蓝浅底。没有昵称时显示人形图标。
class AppAvatar extends StatelessWidget {
  const AppAvatar({super.key, this.initial, this.size = AppSizes.avatar});

  final String? initial;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: context.colors.primaryContainer,
      foregroundColor: context.colors.onPrimaryContainer,
      child: initial == null || initial!.isEmpty
          ? const Icon(Icons.person_rounded)
          : Text(initial!, style: context.textStyles.titleLarge),
    );
  }
}
