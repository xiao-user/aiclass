import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';

part 'practice_models.freezed.dart';
part 'practice_models.g.dart';

/// 一组练习的种类（对应网关的 `kinds`）。
enum PracticeSetKind { mixed, challenge, chapter, diagnostic }

/// 一道题在一组里的角色：为什么放这道。
enum PlanRole { focus, prerequisite, probe, review, challenge }

/// 逐题模式的一组为什么结束（`POST /v1/practice/next` 的 `stop`；[offline] 是下一题取不到）。
enum AdaptiveStopReason {
  mastered('mastered'),
  spinning('spinning'),
  tooHard('too_hard'),
  exhausted('exhausted'),
  size('size'),
  offline('offline');

  const AdaptiveStopReason(this.wire);

  final String wire;

  static AdaptiveStopReason fromWire(String? value) => values.firstWhere(
    (r) => r.wire == value,
    orElse: () => AdaptiveStopReason.size,
  );
}

/// 推荐理由的代码。网关只给代码，客户端翻译成人话（`labels.dart`）。
enum ReasonCode {
  weak,
  prerequisite,
  probe,
  review,
  challenge,
  diagnostic,
  skill,

  /// 逐题模式：这个细则剩下的题对他都太容易了，出最难的一道确认一下。
  confirm,

  /// 上次讲题确认的误解（客户端按错题里的 `focusSkill` 加的一组；网关不下发这个代码）。
  diagnosis,
}

@freezed
abstract class PlanReason with _$PlanReason {
  const factory PlanReason({
    @JsonKey(unknownEnumValue: ReasonCode.weak) required ReasonCode code,

    /// 主要涉及的知识点。
    String? kp,

    /// `skill` 时：练的是哪个细分知识点（细则）；它所在的章是 [kp]，[mastery] 是这一章的掌握度。
    String? skill,

    /// 它当前的掌握度（百分比）。
    int? mastery,

    /// `prerequisite` 时：被这个前置拖累的下游知识点和它的掌握度。
    String? otherKp,
    int? otherMastery,

    /// `diagnosis` 时：讲题确认的那句误解（客户端从错题本带来，网关不会下发）。
    String? text,
  }) = _PlanReason;

  factory PlanReason.fromJson(Map<String, dynamic> json) =>
      _$PlanReasonFromJson(json);
}

/// 推荐出来的一道题：只有编号和用来解释的元数据，题干要另外取。
@freezed
abstract class PlannedProblem with _$PlannedProblem {
  const factory PlannedProblem({
    required String id,
    @JsonKey(name: 'kp') required List<String> kpIds,

    /// 这道题为哪个知识点而选（掌握度主要记在它头上）。
    required String focusKp,
    required int difficulty,
    required ProblemType type,
    @Default(false) bool figures,
    @JsonKey(unknownEnumValue: PlanRole.focus) required PlanRole role,

    /// 预计答对率（含选择题的猜测成分）。
    required double predicted,

    /// 题池里 AI 出的题是 ai（题库题优先，AI 题只补缺口）。
    @JsonKey(unknownEnumValue: ProblemOrigin.bank)
    @Default(ProblemOrigin.bank)
    ProblemOrigin origin,

    /// 逐题模式（`POST /v1/practice/next`）才有：网关估的题目难度（Elo 的 b）、这道题标签的细则、
    /// 这次选题的编号（判分时带回去）。
    double? b,
    @Default(<String>[]) List<String> skills,
    String? selection,
  }) = _PlannedProblem;

  factory PlannedProblem.fromJson(Map<String, dynamic> json) =>
      _$PlannedProblemFromJson(json);
}

/// 一组练习。
@freezed
abstract class PracticeSetPlan with _$PracticeSetPlan {
  const PracticeSetPlan._();

  const factory PracticeSetPlan({
    required String id,
    @JsonKey(unknownEnumValue: PracticeSetKind.mixed)
    required PracticeSetKind kind,
    required String focusKp,
    required double predictedSuccess,
    @Default(<PlanReason>[]) List<PlanReason> reasons,
    required List<PlannedProblem> problems,

    /// 「练这个细则」的组：细则的 id，和这一组前面有几题标着它；别的组（和找不到标着它的题时）是 null 和 0。
    String? skill,
    @Default(0) int skillMatched,

    /// 逐题模式（AI 精准学第一版）：题是一道一道加进来的，[limit] 是这一组最多几题。
    @Default(false) bool adaptive,
    int? limit,
  }) = _PracticeSetPlan;

  factory PracticeSetPlan.fromJson(Map<String, dynamic> json) =>
      _$PracticeSetPlanFromJson(json);

  int get size => problems.length;

  /// 预计要多少分钟：选择题约 1 分钟，填空题 1.5 分钟，解答题 2.5 分钟。
  int get estimatedMinutes {
    final seconds = problems.fold<int>(
      0,
      (sum, p) =>
          sum +
          switch (p.type) {
            ProblemType.choice => 60,
            ProblemType.fill => 90,
            ProblemType.solve => 150,
          },
    );
    return (seconds / 60).ceil();
  }

  /// 这一组涉及的全部知识点（按出现顺序，去重）。
  List<String> get kpIds => [
    ...{for (final p in problems) ...p.kpIds},
  ];
}

/// 学生的一次作答（发给网关判分）。
enum AnswerKind { choice, number, expression }

@freezed
abstract class PlayerAnswer with _$PlayerAnswer {
  const factory PlayerAnswer({
    required AnswerKind kind,
    required String value,
  }) = _PlayerAnswer;

  factory PlayerAnswer.fromJson(Map<String, dynamic> json) =>
      _$PlayerAnswerFromJson(json);
}

/// 判分结果。标准答案和解析只在作答之后才有。
@freezed
abstract class CheckResult with _$CheckResult {
  const factory CheckResult({
    required bool correct,

    /// 可以直接显示的标准答案（选择题是"选项字母. 内容"，其他是带 `$…$` 的式子）。
    required String answerLabel,
    String? solution,
    @JsonKey(name: 'kp') @Default(<String>[]) List<String> kpIds,
    @Default(2) int difficulty,

    /// false：这道题已下架（举报、作答数据异常），这次作答不计学情，只记活动。
    @Default(true) bool evidence,
    @JsonKey(unknownEnumValue: ProblemOrigin.bank)
    @Default(ProblemOrigin.bank)
    ProblemOrigin origin,
  }) = _CheckResult;

  factory CheckResult.fromJson(Map<String, dynamic> json) =>
      _$CheckResultFromJson(json);
}

/// 学生觉得一道题有问题时选的理由（`POST /v1/practice/report`）。
enum ProblemReportReason {
  wrongAnswer('wrong_answer'),
  unclear('unclear'),
  display('display'),
  other('other');

  const ProblemReportReason(this.wire);

  /// 发给网关的写法。
  final String wire;
}

/// 一条提示（练习里的「给我一个提示」）：只引导，不含答案。
@freezed
abstract class PracticeHint with _$PracticeHint {
  const factory PracticeHint({
    /// 1 方向（往哪里想）；2 关键一步（先求什么、设什么）。
    required int level,
    required String hint,

    /// 模型根据这道题生成的（显示"AI 生成"）；false 是通用提示（没连上模型、出错、没过检查时）。
    @Default(true) bool ai,
  }) = _PracticeHint;

  factory PracticeHint.fromJson(Map<String, dynamic> json) =>
      _$PracticeHintFromJson(json);
}

/// 题库里一个知识点有多少题（章节页的"这一章有 N 道题"）。
@freezed
abstract class KpBankStat with _$KpBankStat {
  const factory KpBankStat({
    required String kp,
    @Default(0) int total,
    @Default(0) int choice,
    @Default(0) int fill,
    @Default(0) int solve,
    @Default(0) int d1,
    @Default(0) int d2,
    @Default(0) int d3,
    @Default(0) int figures,
  }) = _KpBankStat;

  factory KpBankStat.fromJson(Map<String, dynamic> json) =>
      _$KpBankStatFromJson(json);
}
