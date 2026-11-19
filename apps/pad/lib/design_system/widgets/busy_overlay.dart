import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import 'state_views.dart';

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
