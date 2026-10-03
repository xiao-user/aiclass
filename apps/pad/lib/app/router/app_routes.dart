/// 路由路径。页面之间跳转只用这里的常量，不手写字符串。
///
/// 全屏流程（拍题、讲题、复习、家长模式）挂在对应主导航分支下，但显示在根导航器上：
/// 这样返回时会回到进入前的那个标签页。
abstract final class AppRoutes {
  static const onboarding = '/onboarding';

  static const home = '/home';
  static const capture = '/home/capture';
  static const crop = '/home/crop';
  static const pick = '/home/pick';
  static const confirm = '/home/confirm';
  static const handwrite = '/home/handwrite';
  static const diagnosis = '/home/diagnosis';
  static String tutor(String sessionId) => '/home/tutor/$sessionId';

  static const mistakes = '/mistakes';
  static String mistake(String id) => '/mistakes/$id';

  static const review = '/review';
  static const reviewSession = '/review/session';

  static const me = '/me';
  static const parentGate = '/me/parent-gate';
  static const parent = '/me/parent';
  static const devBank = '/me/dev-bank';
}
