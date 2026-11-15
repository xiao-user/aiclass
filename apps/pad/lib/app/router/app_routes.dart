/// 路由路径。页面之间跳转只用这里的常量，不手写字符串。
///
/// 五个主导航目的地是枢纽页（坞里的页面）；全屏流程和所有功能区（拍题、讲题、复习、错题列表、
/// 知识点页、设置、家长模式……）挂在对应分支下，但显示在根导航器上、盖住坞：
/// 这样返回时会回到进入前的那个标签页。
abstract final class AppRoutes {
  static const onboarding = '/onboarding';

  static const home = '/home';
  static const capture = '/home/capture';

  /// 答疑页（功能区）：学生主动提问，不针对某一道题。
  static const ask = '/home/ask';

  /// 拍题讲题页：拍完直接进来，上面题号条、左边整页、右边识别结果和讲题。
  static const solve = '/home/solve';

  /// 框题页：只有「按单题重新框」会到这里。
  static const crop = '/home/crop';
  static const handwrite = '/home/handwrite';
  static const diagnosis = '/home/diagnosis';
  static String tutor(String sessionId) => '/home/tutor/$sessionId';

  /// 课堂模式（功能区）：扫教室大屏上的二维码加入，跟着老师作答、抢答。
  static const classroom = '/home/classroom';

  /// 板书讲解（功能区）：从题目直接观看，不要求先完成一对一。
  static String explain(String sessionId) => '/home/explain/$sessionId';

  /// 错题本的枢纽页。
  static const mistakes = '/mistakes';

  /// 错题列表（功能区：列表 + 详情），筛选条件在进入前设好。
  static const mistakeList = '/mistakes/list';
  static const mistakeSubjects = '/mistakes/subjects';
  static String mistakesForSubject(String subject) =>
      '$mistakeList?subject=$subject';
  static String mistake(String id) => '/mistakes/$id';

  static const practice = '/practice';
  static const practiceSession = '/practice/session';
  static String practiceKp(String id) => '/practice/kp/$id';
  static const practiceTextbook = '/practice/textbook';

  /// 「正在出题」（数学之外的科目，题不够一组时）：练 [kp] 这一章，或者其中的细则 [skill]。
  static const practiceGeneratingPath = '/practice/generating';
  static String practiceGenerating(String kp, {String? skill}) => Uri(
    path: practiceGeneratingPath,
    queryParameters: {'kp': kp, 'skill': ?skill},
  ).toString();

  /// 错题复习的一轮（全屏）；复习概览在练习页的「错题复习」标签里。
  static const reviewSession = '/practice/review-session';

  /// 老的复习入口：跳到练习页的「错题复习」标签。
  static const review = '/review';

  static const graph = '/graph';

  /// 我的（枢纽页）。
  static const me = '/me';
  static const conversations = '/me/conversations';
  static String conversation(String id) => '/me/conversations/$id';
  static String askHistory(String id) => '/home/ask-session/$id';

  /// 设置（功能区）。
  static const settings = '/me/settings';
  static const parentGate = '/me/parent-gate';
  static const parent = '/me/parent';
  static const devBank = '/me/dev-bank';
}
