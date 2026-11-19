import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_block.dart';
import '../../domain/tutor_protocol.dart';
import '../../domain/tutor_session.dart';
import 'block_views.dart';
import 'tutor_thinking_trace.dart';

class DialogueView extends StatefulWidget {
  const DialogueView({
    super.key,
    required this.turns,
    this.statusText,
    this.activities = const [],
    this.responding = false,
    this.header,
    this.trailing,
    this.bottomPadding = AppSpacing.xxl,
    this.padding,
  });

  final List<TutorTurn> turns;
  final String? statusText;
  final List<TutorActivity> activities;
  final bool responding;

  final Widget? header;

  final Widget? trailing;

  final double bottomPadding;
  final EdgeInsetsGeometry? padding;

  @override
  State<DialogueView> createState() => _DialogueViewState();
}

class _DialogueViewState extends State<DialogueView> {
  final _scroll = ScrollController();
  bool _follow = true;

  final _seen = <String>{};

  final _arriving = <String>{};

  @override
  void initState() {
    super.initState();
    _seen.addAll(widget.turns.map((turn) => turn.id));
    _jumpToLatest(animate: false);
  }

  @override
  void didUpdateWidget(DialogueView oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final turn in widget.turns) {
      if (_seen.add(turn.id)) _arriving.add(turn.id);
    }
    final contentChanged =
        !listEquals(oldWidget.turns, widget.turns) ||
        oldWidget.statusText != widget.statusText ||
        !listEquals(oldWidget.activities, widget.activities);
    if (_follow && contentChanged) _jumpToLatest();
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

  AnswerVerdict? _verdictAfter(int at) {
    if (at + 1 >= widget.turns.length) return null;
    final next = widget.turns[at + 1];
    if (next.role != TurnRole.tutor) return null;
    final verdict = next.blocks.whereType<VerdictBlock>().firstOrNull?.verdict;
    return verdict == AnswerVerdict.unknown ? null : verdict;
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.statusText;
    final header = widget.header;
    final lead = header == null ? 0 : 1;
    final hasTrace = widget.activities.isNotEmpty;
    final traceAt =
        widget.turns.lastIndexWhere((turn) => turn.role == TurnRole.student) +
        1;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ListView.builder(
            controller: _scroll,
            padding:
                widget.padding ??
                EdgeInsets.fromLTRB(
                  AppSpacing.l,
                  AppSpacing.l,
                  AppSpacing.l,
                  widget.bottomPadding,
                ),
            itemCount:
                lead +
                widget.turns.length +
                (hasTrace ? 1 : 0) +
                (status == null ? 0 : 1) +
                (widget.trailing == null ? 0 : 1),
            itemBuilder: (context, index) {
              if (header != null && index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.m),
                  child: header,
                );
              }
              if (widget.trailing != null &&
                  index ==
                      lead +
                          widget.turns.length +
                          (hasTrace ? 1 : 0) +
                          (status == null ? 0 : 1)) {
                return Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.m),
                  child: widget.trailing,
                );
              }
              var at = index - lead;
              if (hasTrace) {
                if (at == traceAt) {
                  return TutorThinkingTrace(
                    activities: widget.activities,
                    responding: widget.responding,
                    interrupted:
                        !widget.responding &&
                        (widget.turns.lastOrNull?.role != TurnRole.tutor ||
                            widget.turns.last.interrupted),
                  );
                }
                if (at > traceAt) at--;
              }
              if (at == widget.turns.length) {
                return _StatusLine(text: status!);
              }
              final turn = widget.turns[at];
              final arriving = _arriving.contains(turn.id);
              final animate =
                  arriving &&
                  (turn.role == TurnRole.student ||
                      turn.blocks.isNotEmpty ||
                      turn.interrupted);
              if (animate) _arriving.remove(turn.id);
              return Padding(
                key: ValueKey(turn.id),
                padding: const EdgeInsets.only(bottom: AppSpacing.m),
                child: turn.role == TurnRole.student
                    ? PopIn(
                        play: animate,
                        from: 0.85,
                        spring: AppSprings.snappy,
                        child: _StudentBubble(
                          turn: turn,
                          verdict: _verdictAfter(at),
                          playVerdict:
                              at + 1 < widget.turns.length &&
                              _arriving.contains(widget.turns[at + 1].id),
                        ),
                      )
                    : StaggerIn(
                        index: 0,
                        play: animate,
                        child: _TutorReply(turn: turn, arriving: arriving),
                      ),
              );
            },
          ),
        ),
        if (!_follow)
          Positioned(
            right: AppSpacing.l,
            bottom: AppSpacing.l,
            child: AppFab.small(
              tooltip: context.l10n.tutorBackToLatest,
              onPressed: () {
                setState(() => _follow = true);
                _jumpToLatest();
              },
              icon: AppIcons.arrowDown,
            ),
          ),
      ],
    );
  }
}

class _TutorReply extends StatefulWidget {
  const _TutorReply({required this.turn, required this.arriving});

  final TutorTurn turn;

  final bool arriving;

  @override
  State<_TutorReply> createState() => _TutorReplyState();
}

class _TutorReplyState extends State<_TutorReply> {
  late final bool _reveal;

  @override
  void initState() {
    super.initState();
    _reveal = widget.arriving;
  }

  @override
  Widget build(BuildContext context) {
    final turn = widget.turn;
    final l10n = context.l10n;
    if (turn.blocks.isEmpty && !turn.interrupted) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.aiCardMaxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final block in turn.blocks)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.m),
                child: TutorBlockView(
                  block: block,
                  streaming: turn.streaming,
                  reveal: _reveal,
                ),
              ),
            if (turn.interrupted)
              Text(
                l10n.tutorInterrupted,
                style: context.textStyles.labelMedium?.copyWith(
                  color: context.tone(AppTone.hint).onContainer,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StudentBubble extends StatelessWidget {
  const _StudentBubble({
    required this.turn,
    this.verdict,
    this.playVerdict = false,
  });

  final TutorTurn turn;

  final AnswerVerdict? verdict;
  final bool playVerdict;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final bubble = ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: AppSizes.studentBubbleMaxWidth,
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.studentBubble,
          shape: AppShapes.of(AppRadii.studentBubble),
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
    );
    final verdict = this.verdict;
    return Align(
      alignment: Alignment.centerRight,
      child: verdict == null
          ? bubble
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopIn(
                  play: playVerdict,
                  spring: AppSprings.snappy,
                  child: _VerdictMark(verdict: verdict),
                ),
                const SizedBox(width: AppSpacing.s),
                Flexible(child: bubble),
              ],
            ),
    );
  }
}

class _VerdictMark extends StatelessWidget {
  const _VerdictMark({required this.verdict});

  final AnswerVerdict verdict;

  @override
  Widget build(BuildContext context) {
    final correct = verdict == AnswerVerdict.correct;
    final tone = context.tone(correct ? AppTone.success : AppTone.corrective);
    final l10n = context.l10n;
    return Semantics(
      label: correct ? l10n.practiceCorrectTitle : l10n.practiceWrongTitle,
      child: Icon(
        correct ? AppIcons.success : AppIcons.corrective,
        size: AppIconSizes.m,
        color: tone.marker,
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
      child: AiStatusLine(label: text, style: context.textStyles.bodyMedium),
    );
  }
}
