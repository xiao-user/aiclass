import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import 'state_views.dart';

/// 盖住整个内容区的"处理中"遮罩，放在 `Stack` 最上层（识别题目、处理图片时）。
/// 底色取当前主题的页面底色（浅色主题是纸张白，深色界面是深灰），所以文字自动可读；
/// 同时挡住下面的点击，避免处理中重复操作。
class BusyOverlay extends StatelessWidget {
  const BusyOverlay({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colors.surface.withValues(alpha: 0.8),
      child: LoadingView(message: message),
    );
  }
}
