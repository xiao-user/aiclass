import 'package:flutter/widgets.dart';

import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';
export 'labels.dart';

/// 所有界面文案都放在 `arb/app_zh.arb`，代码里通过 `context.l10n.xxx` 读取。
extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
