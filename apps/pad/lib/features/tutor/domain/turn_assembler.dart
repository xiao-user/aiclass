import 'tutor_block.dart';
import 'tutor_protocol.dart';
import 'tutor_session.dart';

/// 把网关推送的事件逐个折叠进会话状态。纯函数，便于测试。
///
/// 模拟服务和远程网关推送的是同一套事件，界面代码因此只有一条路径。
abstract final class TurnAssembler {
  static TutorSession apply(
    TutorSession session,
    TutorEvent event,
    DateTime now,
  ) {
    switch (event) {
      case TurnStarted(:final turnId, :final phase):
        return session.copyWith(
          turns: [
            ...session.turns.where((turn) => turn.id != turnId),
            TutorTurn(id: turnId, role: TurnRole.tutor, streaming: true),
          ],
          phase: phase ?? session.phase,
          // awaiting、hint 只在 turn_completed 时更新：被打断的一轮不生效（ai-protocol.md 4.8）
          updatedAt: now,
        );

      case BlockStarted(
        :final turnId,
        :final blockId,
        :final blockType,
        :final level,
        :final tone,
      ):
        final block = _emptyStreamable(
          blockType,
          blockId,
          level: level,
          tone: tone,
        );
        if (block == null) return session;
        return _updateTurn(
          session,
          turnId,
          (turn) => turn.copyWith(blocks: [...turn.blocks, block]),
        );

      case BlockDelta(:final turnId, :final blockId, :final delta):
        return _updateTurn(
          session,
          turnId,
          (turn) => turn.copyWith(
            blocks: [
              for (final b in turn.blocks)
                if (b.id == blockId) _append(b, delta) else b,
            ],
          ),
        );

      case BlockCompleted(:final turnId, :final block):
        return _updateTurn(session, turnId, (turn) {
          final exists = turn.blocks.any((b) => b.id == block.id);
          return turn.copyWith(
            blocks: exists
                ? [
                    for (final b in turn.blocks)
                      if (b.id == block.id) block else b,
                  ]
                : [...turn.blocks, block],
          );
        });

      case TurnCompleted(
        :final turnId,
        :final phase,
        :final awaiting,
        :final hint,
        :final progress,
        :final outcome,
      ):
        final updated = _updateTurn(
          session,
          turnId,
          (turn) => turn.copyWith(streaming: false),
        );
        return updated.copyWith(
          phase: phase,
          awaiting: awaiting,
          hint: hint,
          progress: progress ?? updated.progress,
          outcome: outcome ?? updated.outcome,
          completedAt: outcome != null ? now : updated.completedAt,
          updatedAt: now,
        );

      case StatusEvent() || TutorErrorEvent() || UnknownTutorEvent():
        return session;
    }
  }

  /// 最后一轮如果还在输出，标记为被打断（断网、退出 App 后恢复时调用）。
  static TutorSession markInterrupted(TutorSession session) {
    if (!session.isStreaming) return session;
    final last = session.turns.last;
    return session.copyWith(
      turns: [
        ...session.turns.take(session.turns.length - 1),
        last.copyWith(streaming: false, interrupted: true),
      ],
    );
  }

  static TutorSession _updateTurn(
    TutorSession session,
    String turnId,
    TutorTurn Function(TutorTurn) change,
  ) {
    final index = session.turns.indexWhere((t) => t.id == turnId);
    if (index == -1) return session;
    final turns = [...session.turns];
    turns[index] = change(turns[index]);
    return session.copyWith(turns: turns);
  }

  static TutorBlock? _emptyStreamable(
    String type,
    String id, {
    int? level,
    FeedbackTone? tone,
  }) {
    return switch (type) {
      'text' => TutorBlock.text(id: id, markdown: ''),
      'question' => TutorBlock.question(id: id, markdown: ''),
      'hint' => TutorBlock.hint(id: id, level: level ?? 1, markdown: ''),
      'feedback' => TutorBlock.feedback(
        id: id,
        tone: tone ?? FeedbackTone.neutral,
        markdown: '',
      ),
      _ => null,
    };
  }

  static TutorBlock _append(TutorBlock block, String delta) {
    return switch (block) {
      final TextBlock b => b.copyWith(markdown: b.markdown + delta),
      final QuestionBlock b => b.copyWith(markdown: b.markdown + delta),
      final HintBlock b => b.copyWith(markdown: b.markdown + delta),
      final FeedbackBlock b => b.copyWith(markdown: b.markdown + delta),
      _ => block,
    };
  }
}
