import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'feedback/app_feedback.dart';
import 'forui/forui_theme.dart';
import 'tokens/typography.dart';

class AppDesignScope extends StatelessWidget {
  const AppDesignScope({
    super.key,
    required this.child,
    this.feedback = const NoFeedback(),
  });

  final Widget child;

  final FeedbackSink feedback;

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      FLocalizations.localizationsDelegates;

  @override
  Widget build(BuildContext context) => AppFeedbackScope(
    sink: feedback,
    child: _ForuiThemeScope(child: FToaster(child: child)),
  );
}

class AppDarkScope extends StatelessWidget {
  const AppDarkScope({super.key, required this.child});

  final Widget child;

  static final ThemeData _dark = AppTheme.dark();

  @override
  Widget build(BuildContext context) => Theme(
    data: _dark,
    child: _ForuiThemeScope(child: child),
  );
}

class AppLightScope extends StatelessWidget {
  const AppLightScope({super.key, required this.child});

  final Widget child;
  static final ThemeData _light = AppTheme.light();

  @override
  Widget build(BuildContext context) => Theme(
    data: _light,
    child: _ForuiThemeScope(child: child),
  );
}

class AppReadingScope extends StatefulWidget {
  const AppReadingScope({super.key, required this.child});

  final Widget child;

  @override
  State<AppReadingScope> createState() => _AppReadingScopeState();
}

class _AppReadingScopeState extends State<AppReadingScope> {
  ThemeData? _source;
  late ThemeData _reading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!identical(theme, _source)) {
      _source = theme;
      _reading = theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: AppTypography.readingFontFamily,
          fontFamilyFallback: AppTypography.fontFamilyFallback,
        ),
      );
    }
    return Theme(
      data: _reading,
      child: _ForuiThemeScope(child: widget.child),
    );
  }
}

class _ForuiThemeScope extends StatefulWidget {
  const _ForuiThemeScope({required this.child});

  final Widget child;

  @override
  State<_ForuiThemeScope> createState() => _ForuiThemeScopeState();
}

class _ForuiThemeScopeState extends State<_ForuiThemeScope> {
  ThemeData? _source;
  late FThemeData _forui;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!identical(theme, _source)) {
      _source = theme;
      _forui = AppForuiTheme.of(theme);
    }
    return FTheme(data: _forui, child: widget.child);
  }
}
