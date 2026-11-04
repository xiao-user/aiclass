// iOS 原生字体与数学渲染；沿用内存数据、替身模型和确定的讲解状态。
// flutter test integration_test/explain_visual_test.dart -d SIMULATOR_ID
//   --dart-define=BOARD_VISUAL_PROOF=true --dart-define=BOARD_NATIVE_PROOF=true
import 'package:integration_test/integration_test.dart';

import '../test/features/tutor/explain_layout_test.dart' as layout;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  layout.main();
}
