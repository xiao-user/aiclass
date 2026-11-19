import 'package:integration_test/integration_test.dart';

import '../test/features/tutor/explain_layout_test.dart' as layout;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  layout.main();
}
