abstract final class AppRoutes {
  static const onboarding = '/onboarding';

  static const home = '/home';
  static const capture = '/home/capture';

  static const ask = '/home/ask';

  static const solve = '/home/solve';

  static const crop = '/home/crop';
  static const handwrite = '/home/handwrite';
  static const diagnosis = '/home/diagnosis';
  static String tutor(String sessionId) => '/home/tutor/$sessionId';

  static const classroom = '/home/classroom';

  static String explain(String sessionId) => '/home/explain/$sessionId';

  static const mistakes = '/mistakes';

  static const mistakeList = '/mistakes/list';
  static const mistakeSubjects = '/mistakes/subjects';
  static String mistakesForSubject(String subject) =>
      '$mistakeList?subject=$subject';
  static String mistake(String id) => '/mistakes/$id';

  static const practice = '/practice';
  static const practiceSession = '/practice/session';
  static String practiceKp(String id) => '/practice/kp/$id';
  static const practiceTextbook = '/practice/textbook';

  static const practiceGeneratingPath = '/practice/generating';
  static String practiceGenerating(String kp, {String? skill}) => Uri(
    path: practiceGeneratingPath,
    queryParameters: {'kp': kp, 'skill': ?skill},
  ).toString();

  static const reviewSession = '/practice/review-session';

  static const review = '/review';

  static const graph = '/graph';

  static const me = '/me';
  static const conversations = '/me/conversations';
  static String conversation(String id) => '/me/conversations/$id';
  static String askHistory(String id) => '/home/ask-session/$id';

  static const settings = '/me/settings';
  static const parentGate = '/me/parent-gate';
  static const parent = '/me/parent';
  static const devBank = '/me/dev-bank';
}
