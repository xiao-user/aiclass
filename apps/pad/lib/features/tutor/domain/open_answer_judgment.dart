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
