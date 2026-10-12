import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';

/// 「结束讲题」的确认弹窗。「继续讲」是主按钮：不拦着学生退出，但让"继续"更容易点到
/// （会话完成率 ≥ 75% 是产品指标）。返回 true 表示确认结束。
Future<bool> confirmEndTutor(BuildContext context) async {
  final l10n = context.l10n;
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      title: l10n.tutorEndConfirmTitle,
      message: l10n.tutorEndConfirmMessage,
      actions: [
        AppButton.text(
          label: l10n.tutorEnd,
          onPressed: () => Navigator.pop(context, true),
        ),
        AppButton.primary(
          label: l10n.tutorKeepGoing,
          size: AppButtonSize.medium,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
  return ok == true;
}
