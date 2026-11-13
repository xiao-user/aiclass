/// 课堂协议 classroom/1 的 Dart 模型和学生端协议核心（学生端课堂模式用）。
///
/// 模型由 `spec/classroom-v1.asyncapi.yaml` 生成，不要手改 `src/generated/`；
/// 改协议先改定义，再在 `packages/classroom-protocol/ts` 下运行 `npm run gen`。
library;

export 'src/client/connection.dart';
export 'src/client/hub_http.dart';
export 'src/client/ids.dart';
export 'src/client/join_link.dart';
export 'src/client/session.dart';
export 'src/generated/classroom_v1.dart';
