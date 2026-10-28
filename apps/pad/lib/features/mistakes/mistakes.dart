/// 错题本功能的公开接口。其他功能只能通过这个文件使用错题模块。
library;

export 'data/mistake_providers.dart';
export 'domain/mistake_entry.dart';
export 'domain/mistake_repository.dart';
export 'domain/mistake_rules.dart';
export 'presentation/open_mistakes.dart' show openMistakesFor;
export 'presentation/widgets/mistake_draft_card.dart' show MistakeDraftCard;
