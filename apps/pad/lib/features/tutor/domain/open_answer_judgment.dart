/// 判题结果只供引擎决定是否推进，模型不可直接控制步骤。
enum OpenAnswerVerdict { correct, partial, incorrect, offTopic, uncertain }

class OpenAnswerJudgment {
  const OpenAnswerJudgment(
    this.verdict, {
    this.confidence = 1,
    this.feedback = '',
  });
  final OpenAnswerVerdict verdict;
  final double confidence;
  final String feedback;
}
