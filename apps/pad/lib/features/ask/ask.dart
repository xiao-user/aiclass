/// 答疑功能的公开接口（docs/product/features/ask.md）。其他功能只能通过这个文件使用答疑模块。
library;

export 'data/ask_providers.dart' show askContextProvider, askRepositoryProvider;
export 'data/selection_reader.dart' show selectionReaderProvider;
export 'domain/ask_models.dart';
export 'domain/ask_repository.dart';
export 'presentation/ask_page.dart' show AskPage;
export 'presentation/circle_ask_panel.dart' show CircleAskPanel;
