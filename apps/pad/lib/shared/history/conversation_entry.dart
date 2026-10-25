/// 面向学生的公开历史；payload 是端侧公开会话，绝不是服务端检查点。
enum ConversationKind { tutor, ask, circle }

class ConversationEntry {
  const ConversationEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.startedAt,
    required this.updatedAt,
    required this.payload,
    this.context = const {},
    this.origin = const {},
    this.binding,
    this.closed = false,
    this.deleted = false,
    this.pendingDelete = false,
  });
  final String id, title;
  final ConversationKind kind;
  final DateTime startedAt, updatedAt;
  final Map<String, dynamic> payload, context, origin;
  final String? binding;
  final bool closed, deleted, pendingDelete;

  factory ConversationEntry.fromJson(Map<String, dynamic> json) =>
      ConversationEntry(
        id: json['id'] as String,
        kind: ConversationKind.values.byName(json['kind'] as String),
        title: json['title'] as String,
        startedAt: DateTime.parse(json['startedAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        payload: Map<String, dynamic>.from(json['payload'] as Map? ?? {}),
        context: Map<String, dynamic>.from(json['context'] as Map? ?? {}),
        origin: Map<String, dynamic>.from(json['origin'] as Map? ?? {}),
        binding: json['binding'] as String?,
        closed: json['closed'] == true,
        deleted: json['deleted'] == true,
        pendingDelete: json['pendingDelete'] == true,
      );

  /// 兼容既有讲题；无法证明网关归属的旧记录只供回看。
  factory ConversationEntry.legacyTutor(Map<String, dynamic> json) {
    final started = DateTime.parse(json['startedAt'] as String);
    return ConversationEntry(
      id: json['id'] as String,
      kind: ConversationKind.tutor,
      title: (json['problem'] as Map)['stem'] as String,
      startedAt: started,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? started,
      payload: json,
      closed: json['outcome'] != null || json['abandoned'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'id': id,
    'kind': kind.name,
    'title': title,
    'startedAt': startedAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'payload': payload,
    'context': context,
    'origin': origin,
    'binding': binding,
    'closed': closed,
    'deleted': deleted,
    'pendingDelete': pendingDelete,
  };
}
