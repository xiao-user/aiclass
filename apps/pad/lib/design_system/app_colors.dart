import 'package:material_ui/material_ui.dart';

import 'tokens/palette.dart';
import 'tokens/radix_colors.dart';

/// Material ColorScheme 之外的语义颜色：学习反馈（对、提示、还差一点、总结）、
/// 纸张与笔迹、对话气泡、AI 标识、遮罩。
///
/// 页面通常不直接取这里的颜色，而是给组件传 `AppTone`（见 app_tone.dart）。
/// 每个语义色都有"鲜亮标记 / 浅底 / 浅底上的文字"三件套，浅色和深色各一套，
/// 可读强调色经 AppToneColors 解析，对比度由 test/design_system/color_contrast_test.dart 保证：
/// 文字 ≥ 4.5:1，图标和描边 ≥ 3:1。
///
/// 对错永远同时用"颜色 + 图标 + 文字"表达，不能只靠颜色；
/// 答错用 [corrective]；不可恢复的操作使用 danger 语义。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.brandFill,
    required this.onBrandFill,
    required this.brandEdge,
    required this.confident,
    required this.confidentContainer,
    required this.onConfidentContainer,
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
    required this.brandSubtle,
    required this.confidentSubtle,
    required this.successSubtle,
    required this.hintSubtle,
    required this.correctiveSubtle,
    required this.summarySubtle,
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
    required this.canvas,
    required this.block,
    required this.inset,
  });

  /// 全透明（给原生控件设置背景用），不是一个"颜色决定"。
  static const Color transparent = AppPalette.transparent;

  /// 品牌鲜亮填充与其文字、底边；正文蓝由 onPrimaryContainer 提供。
  final Color brandFill;
  final Color onBrandFill;
  final Color brandEdge;

  /// 有把握：与知识图谱共用 Mint 色系。
  final Color confident;
  final Color confidentContainer;
  final Color onConfidentContainer;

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

  /// 淡底（Radix 2 阶，比各语气的 `*Container`（3 阶）再淡一档）：AI 输出里按类型分的块用——
  /// 讲解里的提问 / 提示 / 反馈 / 方法总结、练习提示卡、板书分组卡、诊断里的错因和状态标签
  /// （03 第 2.1 节「淡底」）。页面不直接取，给 `AppCard` / `AppCallout` / `TagChip`
  /// 传 `subtle: true`，由 `AppToneColors.subtle` 解析；底色上的文字仍用各语气的 `on*Container`。
  /// 品牌语气没有自己的 container 变量（用 ColorScheme.primaryContainer，蓝 3 阶），淡底在这里补。
  final Color brandSubtle;
  final Color confidentSubtle;
  final Color successSubtle;
  final Color hintSubtle;
  final Color correctiveSubtle;
  final Color summarySubtle;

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

  /// 三层底色（03 第 2.7 节）：层级靠块和间距，不靠线。
  /// 页面不直接用，`AppCard` / `AppChip` / `AppTextField` 等按 `AppSurfaceScope`
  /// 记着的"当前在哪一层"自己取（画布 → 块 → 嵌入 → 块……交替）。
  /// 相邻两层的明度比 ≥ 1.1:1，由 test/design_system/color_contrast_test.dart 保证。
  ///
  /// 画布：功能区页面的底。
  final Color canvas;

  /// 块：直接放在画布上的卡片、列表组、面板、底部栏、弹窗。
  final Color block;

  /// 嵌入：块里面的输入框、筛选块、分段、选项块、统计小块；中性语气的底。
  final Color inset;

  static final light = AppColors(
    brandFill: AppPalette.brand,
    onBrandFill: AppPalette.onBrand,
    brandEdge: AppRadixLight.blue10,
    confident: AppPalette.confident,
    confidentContainer: AppRadixLight.mint3,
    onConfidentContainer: AppRadixLight.mint12,
    success: AppRadixLight.green9,
    successContainer: AppRadixLight.green3,
    onSuccessContainer: AppRadixLight.green12,
    hint: AppRadixLight.amber9,
    hintContainer: AppRadixLight.amber3,
    onHintContainer: AppRadixLight.amber12,
    corrective: AppRadixLight.red9,
    correctiveContainer: AppRadixLight.red3,
    onCorrectiveContainer: AppRadixLight.red12,
    summary: AppRadixLight.purple9,
    summaryContainer: AppRadixLight.purple3,
    onSummaryContainer: AppRadixLight.purple12,
    brandSubtle: AppRadixLight.blue2,
    confidentSubtle: AppRadixLight.mint2,
    successSubtle: AppRadixLight.green2,
    hintSubtle: AppRadixLight.amber2,
    correctiveSubtle: AppRadixLight.red2,
    summarySubtle: AppRadixLight.purple2,
    paper: AppPalette.paperWhite,
    paperLine: AppRadixLight.gray6,
    scratchPaper: AppPalette.paperWhite.withValues(alpha: 0.92),
    inkBlack: AppRadixLight.gray12,
    inkBlue: AppRadixLight.blue12,
    inkRed: AppRadixLight.red11,
    studentBubble: AppRadixLight.blue3,
    onStudentBubble: AppRadixLight.blue12,
    aiBadge: AppRadixLight.gray11,
    scrim: AppPalette.black.withValues(alpha: 0.45),
    canvas: AppRadixLight.gray3,
    block: AppPalette.paperWhite,
    inset: AppRadixLight.gray3,
  );

  static final dark = AppColors(
    brandFill: AppPalette.brand,
    onBrandFill: AppPalette.onBrand,
    brandEdge: AppRadixDark.blue10,
    confident: AppPalette.confident,
    confidentContainer: AppRadixDark.mint3,
    onConfidentContainer: AppRadixDark.mint12,
    success: AppRadixDark.green9,
    successContainer: AppRadixDark.green3,
    onSuccessContainer: AppRadixDark.green12,
    hint: AppRadixDark.amber9,
    hintContainer: AppRadixDark.amber3,
    onHintContainer: AppRadixDark.amber12,
    corrective: AppRadixDark.red9,
    correctiveContainer: AppRadixDark.red3,
    onCorrectiveContainer: AppRadixDark.red12,
    summary: AppRadixDark.purple9,
    summaryContainer: AppRadixDark.purple3,
    onSummaryContainer: AppRadixDark.purple12,
    brandSubtle: AppRadixDark.blue2,
    confidentSubtle: AppRadixDark.mint2,
    successSubtle: AppRadixDark.green2,
    hintSubtle: AppRadixDark.amber2,
    correctiveSubtle: AppRadixDark.red2,
    summarySubtle: AppRadixDark.purple2,
    paper: AppRadixDark.gray2,
    paperLine: AppRadixDark.gray6,
    scratchPaper: AppRadixDark.gray2.withValues(alpha: 0.92),
    inkBlack: AppRadixDark.gray12,
    inkBlue: AppRadixDark.blue11,
    inkRed: AppRadixDark.red11,
    studentBubble: AppRadixDark.blue3,
    onStudentBubble: AppRadixDark.blue12,
    aiBadge: AppRadixDark.gray11,
    scrim: AppPalette.black.withValues(alpha: 0.6),
    canvas: AppRadixDark.gray1,
    block: AppRadixDark.gray3,
    inset: AppRadixDark.gray4,
  );

  @override
  AppColors copyWith({
    Color? brandFill,
    Color? onBrandFill,
    Color? brandEdge,
    Color? confident,
    Color? confidentContainer,
    Color? onConfidentContainer,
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
    Color? brandSubtle,
    Color? confidentSubtle,
    Color? successSubtle,
    Color? hintSubtle,
    Color? correctiveSubtle,
    Color? summarySubtle,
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
    Color? canvas,
    Color? block,
    Color? inset,
  }) {
    return AppColors(
      brandFill: brandFill ?? this.brandFill,
      onBrandFill: onBrandFill ?? this.onBrandFill,
      brandEdge: brandEdge ?? this.brandEdge,
      confident: confident ?? this.confident,
      confidentContainer: confidentContainer ?? this.confidentContainer,
      onConfidentContainer: onConfidentContainer ?? this.onConfidentContainer,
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
      brandSubtle: brandSubtle ?? this.brandSubtle,
      confidentSubtle: confidentSubtle ?? this.confidentSubtle,
      successSubtle: successSubtle ?? this.successSubtle,
      hintSubtle: hintSubtle ?? this.hintSubtle,
      correctiveSubtle: correctiveSubtle ?? this.correctiveSubtle,
      summarySubtle: summarySubtle ?? this.summarySubtle,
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
      canvas: canvas ?? this.canvas,
      block: block ?? this.block,
      inset: inset ?? this.inset,
    );
  }

  @override
  AppColors lerp(covariant AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      brandFill: mix(brandFill, other.brandFill),
      onBrandFill: mix(onBrandFill, other.onBrandFill),
      brandEdge: mix(brandEdge, other.brandEdge),
      confident: mix(confident, other.confident),
      confidentContainer: mix(confidentContainer, other.confidentContainer),
      onConfidentContainer: mix(
        onConfidentContainer,
        other.onConfidentContainer,
      ),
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
      brandSubtle: mix(brandSubtle, other.brandSubtle),
      confidentSubtle: mix(confidentSubtle, other.confidentSubtle),
      successSubtle: mix(successSubtle, other.successSubtle),
      hintSubtle: mix(hintSubtle, other.hintSubtle),
      correctiveSubtle: mix(correctiveSubtle, other.correctiveSubtle),
      summarySubtle: mix(summarySubtle, other.summarySubtle),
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
      canvas: mix(canvas, other.canvas),
      block: mix(block, other.block),
      inset: mix(inset, other.inset),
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
