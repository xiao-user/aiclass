import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// 本地生成的唯一 ID（错题、会话、笔迹等）。
String newId() => _uuid.v4();
