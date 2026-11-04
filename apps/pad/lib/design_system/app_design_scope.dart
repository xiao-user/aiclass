import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'feedback/app_feedback.dart';
import 'forui/forui_theme.dart';
import 'tokens/typography.dart';

/// 设计系统的根：给整个 App 提供 forui 主题和提示条（toast）宿主。
///
/// 放在 `MaterialApp` 的 `builder` 里，位于导航器的上面：路由页面、弹窗、面板都在它下面，
/// 所以组件都能取到主题，提示条也不会随页面跳转消失。主题从 `AppTheme` 翻译而来
/// （见 [AppForuiTheme]），`MaterialApp` 切换浅色 / 深色时它会跟着换。
class AppDesignScope extends StatelessWidget {
  const AppDesignScope({
    super.key,
    required this.child,
    this.feedback = const NoFeedback(),
  });

  final Widget child;

  /// 声音和触感的出口：组件（选项块、按钮）和页面通过 `context.feedback` 触发。
  final FeedbackSink feedback;

  /// 系统文案（弹窗的"关闭"、输入框的剪切复制……）。forui 的这一组已经包含
  /// Material、Cupertino、Widgets 的文案，传给 `MaterialApp.localizationsDelegates`。
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      FLocalizations.localizationsDelegates;

  @override
  Widget build(BuildContext context) => AppFeedbackScope(
    sink: feedback,
    child: _ForuiThemeScope(child: FToaster(child: child)),
  );
}

/// 深色专属界面（拍题、框题）：这棵子树固定用深色主题，不随系统浅色 / 深色变化。
///
/// Material 主题和 forui 主题要一起换，所以深色子树不要自己写 `Theme(data: AppTheme.dark())`，
/// 用这个。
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

/// 深色工作区里的浅色内容面板：Material 与 forui 一起切换。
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

/// 板书等长阅读区域采用系统中文字体，与数学排版配合。
/// 沿用现有字号角色、品牌色与控件；不改变全局装饰字体或主题明暗。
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

/// 把当前的 Material 主题翻译成 forui 主题并提供给子树。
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
    // 构建整套 forui 样式不便宜：只在 Material 主题换了的时候重建
    if (!identical(theme, _source)) {
      _source = theme;
      _forui = AppForuiTheme.of(theme);
    }
    return FTheme(data: _forui, child: widget.child);
  }
}
