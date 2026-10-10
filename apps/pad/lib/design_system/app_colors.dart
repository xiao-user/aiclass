import 'package:material_ui/material_ui.dart';

/// Material ColorScheme 之外的语义颜色：学习反馈（对、提示、还差一点、总结）、
/// 纸张与笔迹、对话气泡、AI 标识、遮罩。
///
/// 页面通常不直接取这里的颜色，而是给组件传 `AppTone`（见 app_tone.dart）。
/// 每个语义色都有"强调色 / 浅底 / 浅底上的文字"三件套，浅色和深色各一套，
/// 对比度由 test/design_system/color_contrast_test.dart 保证：
/// 文字 ≥ 4.5:1，图标和描边 ≥ 3:1。
///
/// 对错永远同时用"颜色 + 图标 + 文字"表达，不能只靠颜色；
/// 答错用 [corrective]（珊瑚橙），不用红色。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.hint,
    required this.hintContainer,
    required this.onHintContainer,
    required this.corrective,
    required this.correctiveContainer,
    required this.onCorrectiveContainer,
    required this.summary,
    required this.summaryContainer,
    required this.onSummaryContainer,
    required this.paper,
    required this.paperLine,
    required this.scratchPaper,
    required this.inkBlack,
    required this.inkBlue,
    required this.inkRed,
    required this.studentBubble,
    required this.onStudentBubble,
    required this.aiBadge,
    required this.scrim,
  });

  /// 全透明（给原生控件设置背景用），不是一个"颜色决定"。
  static const Color transparent = Color(0x00000000);

  /// 做对了、独立完成、已掌握。
  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;

  /// 提示、提醒、网络状态、"该复习了"。
  final Color hint;
  final Color hintContainer;
  final Color onHintContainer;

  /// "还差一点"、错因、"做错了"。
  final Color corrective;
  final Color correctiveContainer;
  final Color onCorrectiveContainer;

  /// 方法总结、要点。
  final Color summary;
  final Color summaryContainer;
  final Color onSummaryContainer;

  final Color paper;
  final Color paperLine;

  /// 草稿纸弹层的底：和 [paper] 同色、带透明度的"半透明的纸"，下面的题目隐约透出来。
  /// 网格和笔迹画在它上面。
  final Color scratchPaper;
  final Color inkBlack;
  final Color inkBlue;
  final Color inkRed;
  final Color studentBubble;
  final Color onStudentBubble;

  /// "AI 生成"标识的文字和图标颜色（合规要求可读，对比度 ≥ 4.5）。
  final Color aiBadge;

  /// 弹窗、护眼提醒后面的遮罩。
  final Color scrim;

  static const light = AppColors(
    success: Color(0xFF1B8E4B),
    successContainer: Color(0xFFE3F5EA),
    onSuccessContainer: Color(0xFF0F5132),
    hint: Color(0xFFB87000),
    hintContainer: Color(0xFFFFF4DB),
    onHintContainer: Color(0xFF6B4500),
    corrective: Color(0xFFD65A2E),
    correctiveContainer: Color(0xFFFDEBE4),
    onCorrectiveContainer: Color(0xFF7A2E12),
    summary: Color(0xFF6D4FC2),
    summaryContainer: Color(0xFFEEE8FF),
    onSummaryContainer: Color(0xFF2A1A66),
    paper: Color(0xFFFFFDF8),
    paperLine: Color(0xFFEFE9DC),
    scratchPaper: Color(0xD6FFFDF8),
    inkBlack: Color(0xFF22252A),
    inkBlue: Color(0xFF2F5BD8),
    inkRed: Color(0xFFCC3D36),
    studentBubble: Color(0xFFE6ECFF),
    onStudentBubble: Color(0xFF1B2B5C),
    aiBadge: Color(0xFF667085),
    scrim: Color(0x73000000),
  );

  static const dark = AppColors(
    success: Color(0xFF4CC38A),
    successContainer: Color(0xFF16372A),
    onSuccessContainer: Color(0xFFBDEFD4),
    hint: Color(0xFFF5B942),
    hintContainer: Color(0xFF3D2F10),
    onHintContainer: Color(0xFFFFE3A8),
    corrective: Color(0xFFFF8E66),
    correctiveContainer: Color(0xFF40241A),
    onCorrectiveContainer: Color(0xFFFFD3C2),
    summary: Color(0xFFC9B8FF),
    summaryContainer: Color(0xFF33285C),
    onSummaryContainer: Color(0xFFE6DEFF),
    paper: Color(0xFF1E2126),
    paperLine: Color(0xFF2C3038),
    scratchPaper: Color(0xD61E2126),
    inkBlack: Color(0xFFE8EAED),
    inkBlue: Color(0xFF8AA8FF),
    inkRed: Color(0xFFFF7B72),
    studentBubble: Color(0xFF26324F),
    onStudentBubble: Color(0xFFDCE4FF),
    aiBadge: Color(0xFF8A93A3),
    scrim: Color(0x99000000),
  );

  @override
  AppColors copyWith({
    Color? success,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? hint,
    Color? hintContainer,
    Color? onHintContainer,
    Color? corrective,
    Color? correctiveContainer,
    Color? onCorrectiveContainer,
    Color? summary,
    Color? summaryContainer,
    Color? onSummaryContainer,
    Color? paper,
    Color? paperLine,
    Color? scratchPaper,
    Color? inkBlack,
    Color? inkBlue,
    Color? inkRed,
    Color? studentBubble,
    Color? onStudentBubble,
    Color? aiBadge,
    Color? scrim,
  }) {
    return AppColors(
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      hint: hint ?? this.hint,
      hintContainer: hintContainer ?? this.hintContainer,
      onHintContainer: onHintContainer ?? this.onHintContainer,
      corrective: corrective ?? this.corrective,
      correctiveContainer: correctiveContainer ?? this.correctiveContainer,
      onCorrectiveContainer:
          onCorrectiveContainer ?? this.onCorrectiveContainer,
      summary: summary ?? this.summary,
      summaryContainer: summaryContainer ?? this.summaryContainer,
      onSummaryContainer: onSummaryContainer ?? this.onSummaryContainer,
      paper: paper ?? this.paper,
      paperLine: paperLine ?? this.paperLine,
      scratchPaper: scratchPaper ?? this.scratchPaper,
      inkBlack: inkBlack ?? this.inkBlack,
      inkBlue: inkBlue ?? this.inkBlue,
      inkRed: inkRed ?? this.inkRed,
      studentBubble: studentBubble ?? this.studentBubble,
      onStudentBubble: onStudentBubble ?? this.onStudentBubble,
      aiBadge: aiBadge ?? this.aiBadge,
      scrim: scrim ?? this.scrim,
    );
  }

  @override
  AppColors lerp(covariant AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      success: mix(success, other.success),
      successContainer: mix(successContainer, other.successContainer),
      onSuccessContainer: mix(onSuccessContainer, other.onSuccessContainer),
      hint: mix(hint, other.hint),
      hintContainer: mix(hintContainer, other.hintContainer),
      onHintContainer: mix(onHintContainer, other.onHintContainer),
      corrective: mix(corrective, other.corrective),
      correctiveContainer: mix(correctiveContainer, other.correctiveContainer),
      onCorrectiveContainer: mix(
        onCorrectiveContainer,
        other.onCorrectiveContainer,
      ),
      summary: mix(summary, other.summary),
      summaryContainer: mix(summaryContainer, other.summaryContainer),
      onSummaryContainer: mix(onSummaryContainer, other.onSummaryContainer),
      paper: mix(paper, other.paper),
      paperLine: mix(paperLine, other.paperLine),
      scratchPaper: mix(scratchPaper, other.scratchPaper),
      inkBlack: mix(inkBlack, other.inkBlack),
      inkBlue: mix(inkBlue, other.inkBlue),
      inkRed: mix(inkRed, other.inkRed),
      studentBubble: mix(studentBubble, other.studentBubble),
      onStudentBubble: mix(onStudentBubble, other.onStudentBubble),
      aiBadge: mix(aiBadge, other.aiBadge),
      scrim: mix(scrim, other.scrim),
    );
  }
}

extension ThemeContextX on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get textStyles => Theme.of(this).textTheme;
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;

  /// 深色主题（夜里）：强调色、庆祝的量都降一档。
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
