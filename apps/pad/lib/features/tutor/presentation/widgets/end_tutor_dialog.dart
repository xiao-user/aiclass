import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';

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
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
  return ok == true;
}
