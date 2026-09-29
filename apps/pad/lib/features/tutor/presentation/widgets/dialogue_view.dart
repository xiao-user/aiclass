import 'package:flutter/material.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_session.dart';
import 'block_views.dart';

/// 对话区。新内容到达时自动滚到底部；学生手动往上翻时停止跟随，并出现「回到最新」。
class DialogueView extends StatefulWidget {
  const DialogueView({super.key, required this.turns, this.statusText});

  final List<TutorTurn> turns;
  final String? statusText;

  @override
  State<DialogueView> createState() => _DialogueViewState();
}

class _DialogueViewState extends State<DialogueView> {
  final _scroll = ScrollController();
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    // 恢复会话时直接停在最新一轮，而不是从第一条开始
    _jumpToLatest(animate: false);
  }

  @override
  void didUpdateWidget(DialogueView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_follow) _jumpToLatest();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _jumpToLatest({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (animate) {
        _scroll.animateTo(
          target,
          duration: context.motion(AppMotion.normal),
          curve: AppMotion.standard,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  bool _onScroll(ScrollNotification notification) {
    final userDriven =
        notification is UserScrollNotification ||
        (notification is ScrollUpdateNotification &&
            notification.dragDetails != null);
    if (userDriven) {
      final metrics = notification.metrics;
      final atBottom = metrics.pixels >= metrics.maxScrollExtent - 48;
      if (atBottom != _follow) setState(() => _follow = atBottom);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.statusText;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.xxl,
            ),
            itemCount: widget.turns.length + (status == null ? 0 : 1),
            itemBuilder: (context, index) {
              if (index == widget.turns.length) {
                return _StatusLine(text: status!);
              }
              final turn = widget.turns[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.m),
                child: turn.role == TurnRole.student
                    ? _StudentBubble(turn: turn)
                    : _TutorCard(turn: turn),
              );
            },
          ),
        ),
        if (!_follow)
          Positioned(
            right: AppSpacing.l,
            bottom: AppSpacing.l,
            child: FloatingActionButton.small(
              tooltip: context.l10n.tutorBackToLatest,
              onPressed: () {
                setState(() => _follow = true);
                _jumpToLatest();
              },
              child: const Icon(Icons.arrow_downward_rounded),
            ),
          ),
      ],
    );
  }
}

class _TutorCard extends StatelessWidget {
  const _TutorCard({required this.turn});

  final TutorTurn turn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (turn.blocks.isEmpty && !turn.interrupted) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.aiCardMaxWidth),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final block in turn.blocks)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.m),
                  child: TutorBlockView(
                    block: block,
                    streaming: turn.streaming,
                  ),
                ),
              Row(
                children: [
                  AiBadge(label: l10n.aiGeneratedLabel),
                  if (turn.interrupted) ...[
                    const SizedBox(width: AppSpacing.m),
                    Text(
                      l10n.tutorInterrupted,
                      style: context.textStyles.labelMedium?.copyWith(
                        color: context.tone(AppTone.hint).onContainer,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudentBubble extends StatelessWidget {
  const _StudentBubble({required this.turn});

  final TutorTurn turn;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppSizes.studentBubbleMaxWidth,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.studentBubble,
            borderRadius: AppRadii.studentBubble,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.l,
              vertical: AppSpacing.m,
            ),
            child: MathText(
              turn.displayText ?? '',
              style: context.textStyles.bodyLarge?.copyWith(
                color: colors.onStudentBubble,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: AppIconSizes.s,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: AppSpacing.m),
          Text(
            text,
            style: context.textStyles.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
