import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/problem.dart';
import '../../domain/tutor_protocol.dart';
import 'answer_matcher.dart';

/// 模拟讲题脚本（assets/data/demo_tutor_scripts.json 中每道题的 `tutor` 字段）。
///
/// 脚本只描述"教什么"：每一步的问题、判断标准、常见错误的针对性反馈、四级提示，
/// 以及误解库（常见错误指向其中一条，讲题结果里的诊断从这里来）。
/// "怎么教"（提示解锁、计数、流式输出）由 MockTutorEngine 统一实现。
/// 内容块以 JSON 形式保留，由引擎补上 id 后解析成 TutorBlock。
/// 网关也读这个文件（services/ai-gateway/src/aigateway/tutor/script.py），格式两边一致。
class TutorScript {
  const TutorScript({
    required this.intro,
    required this.steps,
    required this.summary,
    this.variant,
    this.misconceptions = const [],
    this.focusSkill,
    this.canSolve = true,
    this.explanation,
    this.answerStatus = 'unverified',
    this.variantAnswerStatus = 'unverified',
  });

  factory TutorScript.fromJson(Map<String, dynamic> json) => TutorScript(
    intro: _blocks(json['intro']),
    steps: (json['steps'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(ScriptStep.fromJson)
        .toList(growable: false),
    summary: ScriptSummary.fromJson(json['summary'] as Map<String, dynamic>),
    variant: json['variant'] == null
        ? null
        : ScriptVariant.fromJson(json['variant'] as Map<String, dynamic>),
    misconceptions: (json['misconceptions'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(ScriptMisconception.fromJson)
        .toList(growable: false),
    focusSkill: _optionalText(json['focusSkill']),
    canSolve: json['canSolve'] as bool? ?? true,
    answerStatus:
        (json['answerAssessment'] as Map<String, dynamic>?)?['status']
            as String? ??
        'unverified',
    variantAnswerStatus:
        (json['variantAssessment'] as Map<String, dynamic>?)?['status']
            as String? ??
        'unverified',
    explanation: json['explain'] == null ? null : _blocks(json['explain']),
  );

  /// 没有脚本的题目（模拟模式下学生拍了一道真实的题）使用的通用脚本。
  factory TutorScript.generic() => const TutorScript(
    canSolve: false,
    intro: [
      {
        'type': 'text',
        'markdown': '现在是**模拟模式**：只有示例题有完整的分步讲解。我们先练练解题的第一步——读懂题目。',
      },
    ],
    steps: [
      ScriptStep(
        id: 'generic-1',
        phase: TutorPhase.understand,
        ask: [
          {'type': 'question', 'markdown': '用自己的话说一说：这道题**已知什么**，**要求什么**？'},
        ],
        awaiting: AwaitingInput(
          kind: AwaitingKind.text,
          placeholder: '例如：已知……，要求……',
        ),
        accept: AnyAnswer(),
        onCorrect: [
          {
            'type': 'feedback',
            'tone': 'positive',
            'markdown': '说得好！把已知和所求说清楚，题就解决了一半。接入真实的 AI 网关后，这里会针对你的题目继续一步步引导。',
          },
        ],
        hints: ['找一找题目里出现的数字和条件，它们通常就是已知量。', '"求……""……是多少"后面的内容，就是要求的量。'],
      ),
    ],
    summary: ScriptSummary(
      title: '读题的方法',
      points: ['圈出已知条件', '找到要求的量', '想想已知和所求之间有什么关系'],
    ),
  );

  /// 新策略在已有资源内演示；缺资源时如实说明，不用固定读题充当针对性教学。
  TutorScript forAdaptiveTeaching() {
    if (!canSolve) {
      return const TutorScript(
        canSolve: false,
        intro: [],
        steps: [
          ScriptStep(
            id: 'unavailable',
            phase: TutorPhase.understand,
            // 程序写的固定话是老师的话，不画成卡片（和网关的 unavailable_script 一样，2026-11-05）
            ask: [
              {
                'type': 'text',
                'markdown': '这道题的针对性讲解暂时无法准备，请稍后重试；也可以先记下你卡住的地方。',
              },
            ],
            awaiting: AwaitingInput(kind: AwaitingKind.text),
            accept: AnyAnswer(),
          ),
        ],
        summary: ScriptSummary(title: '本次讲题', points: []),
      );
    }
    if (steps.where((s) => s.phase == TutorPhase.answer).length <= 1) {
      return this;
    }
    return TutorScript(
      intro: intro,
      steps: [
        ...steps,
        ScriptStep(
          id: 'verify-original',
          phase: TutorPhase.answer,
          ask: [
            {'type': 'question', 'markdown': '请完整写出这道题各小问的答案，我来一起核对。'},
          ],
          awaiting: const AwaitingInput(kind: AwaitingKind.text),
          accept: TextAnswer([summary.finalAnswer ?? '']),
          hints: ['按小问整理你的结果，并检查是否回答了题目里的全部要求。'],
        ),
      ],
      summary: summary,
      variant: variant,
      misconceptions: misconceptions,
      explanation: explanation,
      answerStatus: answerStatus,
      variantAnswerStatus: variantAnswerStatus,
    );
  }

  final List<Map<String, dynamic>> intro;
  final List<ScriptStep> steps;
  final ScriptSummary summary;
  final ScriptVariant? variant;
  final List<ScriptMisconception> misconceptions;

  /// 讲题里确认了误解时，模拟服务给出的代表细则（和网关的 `outcome.focusSkill` 同一个字段）。
  final String? focusSkill;
  final bool canSolve;
  final String answerStatus;
  final String variantAnswerStatus;

  /// 手写的板书讲解（`explain`：一拍一项，格式同协议 4.13 的 `beat` 去掉 `type` 和 `id`）。
  /// 没写的题，模拟服务用和网关降级一样的朴素板。网关不读这个字段。
  final List<Map<String, dynamic>>? explanation;

  ScriptMisconception? misconception(String? id) =>
      misconceptions.where((m) => m.id == id).firstOrNull;
}

/// 误解库里的一条：这道题学生可能有的一个具体误解，以及它的错因类别。
class ScriptMisconception {
  const ScriptMisconception({
    required this.id,
    required this.description,
    this.cause,
  });

  factory ScriptMisconception.fromJson(Map<String, dynamic> json) =>
      ScriptMisconception(
        id: json['id'] as String,
        description: json['description'] as String,
        cause: ErrorCause.values
            .where((e) => e.name == json['cause'])
            .firstOrNull,
      );

  final String id;

  /// 一句学生听得懂的话，例如"把八折用在了进价上"；讲题结果的 `diagnosis` 用它。
  final String description;
  final ErrorCause? cause;
}

class ScriptStep {
  const ScriptStep({
    required this.id,
    required this.phase,
    required this.ask,
    required this.awaiting,
    required this.accept,
    this.mistakes = const [],
    this.onCorrect = const [],
    this.onWrong = const [],
    this.rephrase = const [],
    this.hints = const [],
  });

  factory ScriptStep.fromJson(Map<String, dynamic> json) => ScriptStep(
    id: json['id'] as String,
    phase: TutorPhase.values.byName(json['phase'] as String),
    ask: _blocks(json['ask']),
    awaiting: AwaitingInput.fromJson(json['awaiting'] as Map<String, dynamic>),
    accept: AnswerSpec.fromJson(json['accept'] as Map<String, dynamic>),
    mistakes: (json['mistakes'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(ScriptMistake.fromJson)
        .toList(growable: false),
    onCorrect: _blocks(json['onCorrect']),
    onWrong: _blocks(json['onWrong']),
    rephrase: _blocks(json['rephrase']),
    hints: (json['hints'] as List<dynamic>? ?? const []).cast<String>(),
  );

  final String id;
  final TutorPhase phase;
  final List<Map<String, dynamic>> ask;
  final AwaitingInput awaiting;
  final AnswerSpec accept;
  final List<ScriptMistake> mistakes;
  final List<Map<String, dynamic>> onCorrect;
  final List<Map<String, dynamic>> onWrong;
  final List<Map<String, dynamic>> rephrase;

  /// 第 i 项是第 i+1 级提示。
  final List<String> hints;
}

/// 常见错误：学生给出某个特定的错误答案时，给出针对性的反馈。
class ScriptMistake {
  const ScriptMistake({
    required this.match,
    required this.feedback,
    this.misconception,
  });

  factory ScriptMistake.fromJson(Map<String, dynamic> json) => ScriptMistake(
    match: AnswerSpec.fromJson(json['match'] as Map<String, dynamic>),
    feedback: json['feedback'] as String,
    misconception: json['misconception'] as String?,
  );

  final AnswerSpec match;
  final String feedback;

  /// 这个错答暴露的误解：误解库里的编号。
  final String? misconception;
}

class ScriptSummary {
  const ScriptSummary({
    required this.title,
    required this.points,
    this.finalAnswer,
    this.suggestedErrorCause,
    this.extra = const [],
  });

  factory ScriptSummary.fromJson(Map<String, dynamic> json) => ScriptSummary(
    title: json['title'] as String,
    points: (json['points'] as List<dynamic>).cast<String>(),
    finalAnswer: json['finalAnswer'] as String?,
    suggestedErrorCause: ErrorCause.values
        .where((e) => e.name == json['suggestedErrorCause'])
        .firstOrNull,
    extra: _blocks(json['extra']),
  );

  final String title;
  final List<String> points;
  final String? finalAnswer;
  final ErrorCause? suggestedErrorCause;

  /// 总结卡之前额外展示的内容，例如完整的函数图像。
  final List<Map<String, dynamic>> extra;
}

class ScriptVariant {
  const ScriptVariant({
    required this.problem,
    required this.step,
    this.solution = const [],
  });

  factory ScriptVariant.fromJson(Map<String, dynamic> json) => ScriptVariant(
    problem: Problem.fromJson(json['problem'] as Map<String, dynamic>),
    step: ScriptStep.fromJson(json['step'] as Map<String, dynamic>),
    solution: _blocks(json['solution']),
  );

  final Problem problem;
  final ScriptStep step;

  /// 变式题做错两次后展示的讲解。
  final List<Map<String, dynamic>> solution;
}

List<Map<String, dynamic>> _blocks(Object? json) =>
    (json as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();

String? _optionalText(Object? json) {
  final text = (json as String?)?.trim();
  return text == null || text.isEmpty ? null : text;
}
