import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../tutor/domain/tutor_block.dart';
import '../domain/ask_models.dart';
import 'ask_controller.dart';
import 'ask_page.dart';

/// 原页面上方的独立答疑，不读写学情。
class CircleAskPanel extends StatelessWidget {
  const CircleAskPanel({
    super.key,
    required this.sessionId,
    required this.question,
    required this.selection,
    required this.preview,
    required this.onClose,
    required this.onReselect,
    required this.onNextStep,
    this.onResponseShown,
    this.onReady,
    this.responseVisible = true,
    this.onDragBy,
    this.archiveOrigin = const {},
  });
  final String sessionId;
  final String question;
  final AskSelection selection;
  final Widget preview;
  final VoidCallback onClose;
  final VoidCallback onReselect;
  final ValueChanged<NextStepBlock> onNextStep;
  final VoidCallback? onResponseShown;
  final VoidCallback? onReady;
  final bool responseVisible;
  final ValueChanged<Offset>? onDragBy;
  final Map<String, dynamic> archiveOrigin;

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      askSelectionProvider(sessionId).overrideWithValue(selection),
      askArchiveOriginProvider(sessionId).overrideWithValue(archiveOrigin),
    ],
    child: _ObserveResponse(
      sessionId: sessionId,
      question: question,
      onReady: onReady,
      child: AskPage(
        key: ValueKey(sessionId),
        sessionId: sessionId,
        initialQuestion: question,
        preview: preview,
        onClose: onClose,
        onReselect: onReselect,
        onNextStep: onNextStep,
        onResponseShown: onResponseShown,
        responseVisible: responseVisible,
        onDragBy: onDragBy,
      ),
    ),
  );
}

class _ObserveResponse extends ConsumerStatefulWidget {
  const _ObserveResponse({
    required this.sessionId,
    required this.question,
    required this.child,
    this.onReady,
  });
  final String sessionId, question;
  final Widget child;
  final VoidCallback? onReady;
  @override
  ConsumerState<_ObserveResponse> createState() => _ObserveResponseState();
}

class _ObserveResponseState extends ConsumerState<_ObserveResponse> {
  bool _reported = false;
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      askControllerProvider((
        sessionId: widget.sessionId,
        question: widget.question,
      )),
    );
    final action =
        state.session?.turns.any(
          (t) => t.blocks.any((b) => b is NextStepBlock),
        ) ??
        false;
    if (!_reported &&
        (state.hasResponseContent ||
            state.error != null ||
            action ||
            (!state.loading && !state.responding))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _reported) return;
        _reported = true;
        widget.onReady?.call();
      });
    }
    return widget.child;
  }
}
