import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../design_system/widgets/board_writing.dart'
    show BoardWriteProgress;
import '../../../l10n/l10n.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../ask/domain/ask_models.dart';
import '../../ask/presentation/ask_controller.dart';
import '../../ask/presentation/ask_page.dart';
import '../domain/explain_board.dart';
import '../domain/explain_playback.dart';
import '../domain/tutor_block.dart';
import 'explain_controller.dart';
import 'tutor_controller.dart';

/// 板书讲解：宽窗左侧原题、右侧连续解析；窄窗保留原题后上下排列。
/// 教学内容与动作仍由 ExplainController 接收；布局、暂停与求助不改学情。
class ExplainPage extends ConsumerStatefulWidget {
  const ExplainPage({
    super.key,
    required this.sessionId,
    this.problem,
    this.direct = false,
    this.onShown,
  });

  final String sessionId;
  final Problem? problem;
  final bool direct;
  final VoidCallback? onShown;

  @override
  ConsumerState<ExplainPage> createState() => _ExplainPageState();
}

class _ExplainPageState extends ConsumerState<ExplainPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// 一帧最多往前走这么久：切走 App 回来、页面卡了一下，不能一下子跳过好几句。
  static const _maxStep = Duration(milliseconds: 100);

  /// 板自动滚到正在讲的地方时，那一行落在窗口的什么位置（0 顶、1 底）。
  static const _scrollAlignment = 0.35;

  late final _ticker = createTicker(_onTick);
  late final ExplainController _controller;
  final _scroll = ScrollController();
  final _anchors = <String, GlobalKey>{};

  ExplainPlayback _playback = const ExplainPlayback();
  Duration _tickedAt = Duration.zero;

  /// 切走 App 时替学生按下的暂停；回来自动继续。学生自己按的暂停不动它。
  bool _pausedByLifecycle = false;

  /// 播完了：下次进来从头看。
  bool _finished = false;

  /// 收到过拍：重试把拍清空以后，要从头看新的一块，不是接着旧的位置。
  bool _hadBeats = false;
  bool _notifiedShown = false;

  /// 结构只在动作触发时重建；逐帧书写进度仅重绘，避免重新排版数学公式。
  Widget? _board;
  (int, int)? _boardKey;
  final _writing = <String, ValueNotifier<BoardWriteProgress>>{};
  String? _scrolledTo;
  BoardState _boardState = BoardState.empty;
  Size? _viewport;
  bool _following = true;
  ({String id, GlobalKey key, BoardLine line, AskSelection selection})? _help;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 主题、字号与窗口变化后重排，缓存不能保留旧字体或旧宽度。
    _board = null;
    _boardKey = null;
    _scrolledTo = null;
  }

  ExplainViewState get _view => ref.read(_provider);

  NotifierProvider<ExplainController, ExplainViewState> get _provider =>
      explainControllerProvider(
        widget.sessionId,
        problem: widget.direct ? widget.problem : null,
      );

  @override
  void initState() {
    super.initState();
    _controller = ref.read(_provider.notifier);
    _playback = _playback.at(_controller.resumeBeat);
    WidgetsBinding.instance.addObserver(this);
    // 再进来时拍已经在了，不会有“新的一拍到了”来叫醒播放
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncTicker();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    for (final progress in _writing.values) {
      progress.dispose();
    }
    _scroll.dispose();
    _controller.resumeBeat = _finished ? 0 : _playback.beat;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_playback.paused) return;
      _pausedByLifecycle = true;
      _update(_playback.copyWith(paused: true));
    } else if (state == AppLifecycleState.resumed && _pausedByLifecycle) {
      _pausedByLifecycle = false;
      _update(_playback.copyWith(paused: false));
    }
  }

  // ---------------------------------------------------------------- 播放

  void _onTick(Duration elapsed) {
    final step = elapsed - _tickedAt;
    _tickedAt = elapsed;
    final view = _view;
    final before = _playback;
    final after = before.advance(step > _maxStep ? _maxStep : step, view.beats);
    _refreshWriting(view.beats, after);
    final complete = view.complete;
    final changed =
        after.beat != before.beat ||
        after.chars != before.chars ||
        after.status(view.beats, complete: complete) !=
            before.status(view.beats, complete: complete);
    if (changed) {
      setState(() => _playback = after);
    } else {
      _playback = after; // 不满一个字的进度攒着，不用重画
    }
    _syncTicker();
  }

  /// 学生按了控制：换位置、换倍速、暂停 / 继续。
  void _update(ExplainPlayback next) {
    if (!mounted) return;
    _refreshWriting(_view.beats, next);
    setState(() => _playback = next);
    _syncTicker();
  }

  void _refreshWriting(List<BeatBlock> beats, ExplainPlayback playback) {
    final frame = ExplainBoard.writing(beats, playback);
    for (final id in {..._writing.keys, ...frame.progress.keys}) {
      final progress = frame.progress[id] ?? 1.0;
      final showPen = id == frame.cursor;
      final notifier = _writing.putIfAbsent(
        id,
        () => ValueNotifier(BoardWriteProgress(progress, showPen)),
      );
      if (notifier.value.progress != progress ||
          notifier.value.showPen != showPen) {
        notifier.value = BoardWriteProgress(progress, showPen);
      }
    }
  }

  /// 在播才需要每帧推进；停下来（暂停、等生成、播完）就关掉，不白白占帧。
  void _syncTicker() {
    final view = _view;
    final status = _playback.status(view.beats, complete: view.complete);
    _finished = status == ExplainStatus.finished;
    final playing = status == ExplainStatus.playing;
    if (playing && !_ticker.isActive) {
      _tickedAt = Duration.zero;
      unawaited(_ticker.start());
    } else if (!playing && _ticker.isActive) {
      _ticker.stop();
    }
  }

  /// 前后一步：跳过去就接着播，不停在一拍的开头——那时字幕还是空的。
  void _jump(ExplainPlayback target) => _update(target.copyWith(paused: false));

  // ---------------------------------------------------------------- 界面

  @override
  Widget build(BuildContext context) {
    final provider = _provider;
    final view = ref.watch(provider);
    ref.listen(provider, (_, _) => _syncTicker());
    final problem =
        widget.problem ??
        ref.watch(
          tutorControllerProvider(widget.sessionId)
              .select((state) => state.session?.problem),
        );

    if (view.beats.isEmpty) {
      _board = null;
      _boardKey = null;
      if (_hadBeats) {
        _hadBeats = false;
        _scrolledTo = null;
        _playback = _playback.restart();
      }
    } else {
      _hadBeats = true;
      if (!_notifiedShown) {
        _notifiedShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onShown?.call();
        });
      }
    }
    return AppLightScope(
      child: AppReadingScope(
        child: Builder(
          builder: (context) => PopScope(
            canPop: _help == null,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && _help != null) _closeHelp();
            },
            child: AppLessonSheet(
              toolbar: _toolbar(context, view, problem),
              child: view.beats.isEmpty
                  ? _waitingBody(context, view)
                  : _playerBody(context, view, problem),
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    ExplainViewState view,
    Problem? problem,
  ) {
    final l10n = context.l10n;
    final status = _playback.status(view.beats, complete: view.complete);
    final finished = status == ExplainStatus.finished;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          AppIconButton(
            kind: AppIconButtonKind.paper,
            icon: AppIcons.arrowBack,
            tooltip: l10n.commonBack,
            onPressed: () {
              if (_help != null) {
                _closeHelp();
              } else {
                Navigator.maybePop(context);
              }
            },
          ),
          const SizedBox(width: AppSpacing.s),
          if (view.beats.isNotEmpty)
            AppIconButton(
              kind: AppIconButtonKind.paper,
              icon: finished
                  ? AppIcons.retry
                  : _playback.paused
                  ? AppIcons.play
                  : AppIcons.pause,
              tooltip: finished
                  ? l10n.explainReplay
                  : _playback.paused
                  ? l10n.explainResume
                  : l10n.explainPause,
              onPressed: view.beats.isEmpty || _help != null
                  ? null
                  : () => _togglePlayback(finished),
            ),
          const SizedBox(width: AppSpacing.s),
          AppButton.text(
            onPressed: _showSpeedPicker,
            child: AppLessonPill(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _playback.speed == 1 &&
                            constraints.maxWidth >=
                                context.scaled(
                                  AppSizes.explainFullSpeedLabelWidth,
                                )
                        ? l10n.explainStandardSpeed
                        : l10n.explainSpeedValue(_speedLabel(_playback.speed)),
                    style: context.textStyles.labelLarge,
                  ),
                  const SizedBox(width: AppSpacing.s),
                  Transform.rotate(
                    angle: math.pi / 2,
                    child: Icon(
                      AppIcons.chevronRight,
                      size: AppIconSizes.s,
                      color: context.colors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (view.beats.isEmpty)
            Flexible(
              child: Text(
                l10n.explainTitle,
                overflow: TextOverflow.ellipsis,
                style: context.textStyles.labelLarge,
              ),
            )
          else
            AppMenuButton<String>(
              tooltip: l10n.explainOptions,
              items: [
                if (problem != null)
                  AppMenuItem(
                    value: 'problem',
                    label: l10n.explainViewProblem,
                    icon: AppIcons.artPlaceholder,
                  ),
                AppMenuItem(
                  value: 'previous',
                  label: l10n.explainPrevious,
                  icon: AppIcons.chevronLeft,
                ),
                AppMenuItem(
                  value: 'next',
                  label: l10n.explainNext,
                  icon: AppIcons.chevronRight,
                ),
                AppMenuItem(
                  value: 'segment',
                  label: l10n.explainReplaySegment,
                  icon: AppIcons.retry,
                ),
                if (_currentLine != null && _help == null)
                  AppMenuItem(
                    value: 'help',
                    label: l10n.explainHelpLine,
                    icon: AppIcons.hint,
                  ),
                AppMenuItem(
                  value: 'replay',
                  label: l10n.explainReplay,
                  icon: AppIcons.retry,
                ),
              ],
              onSelected: (value) {
                if (value == 'problem' && problem != null) {
                  _showProblem(problem);
                } else if (value == 'previous') {
                  _jump(_playback.previous());
                } else if (value == 'next') {
                  _jump(_playback.next(view.beats));
                } else if (value == 'segment') {
                  _replaySegment(view.beats);
                } else if (value == 'help' && view.beats.isNotEmpty) {
                  _explainLine(
                    problem,
                    view.beats[math.min(_playback.beat, view.beats.length - 1)],
                  );
                } else if (value == 'replay') {
                  _pausedByLifecycle = false;
                  _update(_playback.restart());
                }
              },
              child: SizedBox.square(
                dimension: AppSizes.minTouchTarget,
                child: Icon(
                  AppIcons.more,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showSpeedPicker() async {
    _pausedByLifecycle = false;
    _update(_playback.copyWith(paused: true));
    final chosen = await showAppDialog<double>(
      context: context,
      builder: (context) => AppDialog(
        title: context.l10n.explainSpeedTooltip,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final speed in explainSpeeds)
              AppButton.text(
                icon: speed == _playback.speed ? AppIcons.check : null,
                label: speed == 1
                    ? context.l10n.explainStandardSpeed
                    : context.l10n.explainSpeedValue(_speedLabel(speed)),
                onPressed: () => Navigator.pop(context, speed),
              ),
          ],
        ),
        actions: [
          AppButton.text(
            label: context.l10n.commonClose,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
    if (mounted && chosen != null) _update(_playback.copyWith(speed: chosen));
  }

  void _togglePlayback(bool finished) {
    _pausedByLifecycle = false;
    _update(finished ? _playback.restart() : _playback.togglePaused());
  }

  /// 还没有拍：等第一拍、网关说没有板、或者出错了。
  Widget _waitingBody(BuildContext context, ExplainViewState view) {
    final l10n = context.l10n;
    if (view.error != null) {
      return ErrorView(
        message: l10n.errorMessage(view.error!),
        retryLabel: l10n.commonRetry,
        onRetry: _controller.retry,
      );
    }
    final notice =
        view.notice ?? (view.complete ? l10n.explainUnavailable : null);
    if (notice != null) {
      return EmptyView(
        icon: AppIcons.hint,
        title: notice,
        tone: AppTone.hint,
        actionLabel: l10n.commonBack,
        onAction: () => Navigator.maybePop(context),
      );
    }
    return ThinkingView(message: view.statusText ?? l10n.explainPreparing);
  }

  Widget _playerBody(
    BuildContext context,
    ExplainViewState view,
    Problem? problem,
  ) {
    final beats = view.beats;
    final beat = math.min(_playback.beat, beats.length - 1);
    final current = beats[beat];
    final status = _playback.status(beats, complete: view.complete);
    _refreshWriting(beats, _playback);
    final key = (beat, ExplainBoard.fired(current, _playback.chars));
    if (_boardKey != key || _board == null) {
      _boardKey = key;
      _boardState = ExplainBoard.reduce(
        beats,
        beat: beat,
        chars: _playback.chars,
      );
      _board = _boardOf(context, _boardState);
      _scrollTo(_boardState.focus);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth >= AppBreakpoints.expanded &&
            constraints.maxWidth >=
                context.scaled(AppSizes.explainSpreadMinWidth);
        final board = _boardView(
          context,
          problem,
          current: current,
          status: status,
          view: view,
          wide: wide,
        );
        if (wide) {
          return Row(
            key: const ValueKey('explain-side-by-side'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: AppSizes.explainQuestionFlex,
                child: _help == null
                    ? _problemPane(context, problem)
                    : Column(
                        children: [
                          SizedBox(
                            height:
                                constraints.maxHeight *
                                AppSizes.explainQuestionStackShare,
                            child: _problemPane(context, problem),
                          ),
                          Expanded(child: board),
                        ],
                      ),
              ),
              const AppLessonSeam(),
              Expanded(
                flex: AppSizes.explainAnalysisFlex,
                child: _help == null ? board : _helpPane(context),
              ),
            ],
          );
        }
        if (_help != null &&
            MediaQuery.viewInsetsOf(context).bottom > 0 &&
            constraints.maxHeight * AppSizes.explainHelpShare <
                context.scaled(AppSizes.explainHelpMinHeight)) {
          _viewport = null;
          _scrolledTo = null;
          return _helpPane(context);
        }
        return Column(
          key: const ValueKey('explain-stacked'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_help == null) ...[
              SizedBox(
                height: math.min(
                  context.scaled(AppSizes.explainQuestionStackHeight),
                  constraints.maxHeight * AppSizes.explainQuestionStackShare,
                ),
                child: _problemPane(context, problem, footer: false),
              ),
              const AppLessonSeam(vertical: false),
            ],
            Expanded(child: board),
            if (_help != null) ...[
              const SizedBox(height: AppSpacing.m),
              SizedBox(
                height: constraints.maxHeight * AppSizes.explainHelpShare,
                child: _helpPane(context),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _problemPane(
    BuildContext context,
    Problem? problem, {
    bool footer = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: SingleChildScrollView(
          key: const ValueKey('explain-problem-scroll'),
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: problem == null
              ? Text(
                  context.l10n.explainProblem,
                  style: context.textStyles.bodyLarge,
                )
              : ProblemView(
                  problem: problem,
                  style: context.textStyles.bodyLarge,
                ),
        ),
      ),
      if (footer)
        Padding(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Text(
            context.l10n.tutorAiGeneratedFooter,
            style: context.textStyles.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
    ],
  );

  Widget _boardView(
    BuildContext context,
    Problem? problem, {
    required BeatBlock current,
    required ExplainStatus status,
    required ExplainViewState view,
    required bool wide,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xxl,
          wide ? AppSpacing.xxxl : AppSpacing.xl,
          AppSpacing.xxl,
          AppSpacing.s,
        ),
        child: Row(
          children: [
            SizedBox(
              width: AppSizes.borderStrong * 2,
              height: AppSpacing.l,
              child: ColoredBox(color: context.colors.primary),
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(
                context.l10n.explainAnalysis,
                style: context.textStyles.titleLarge?.copyWith(
                  fontFamily: AppTypography.lessonFontFamily,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            if (status != ExplainStatus.finished && _help == null)
              AppButton.text(
                tone: AppTone.neutral,
                child: Text(
                  context.l10n.explainSkipAnalysis,
                  style: context.textStyles.labelLarge?.copyWith(
                    color: context.colors.onSurfaceVariant,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                onPressed: () => _jump(_playback.skipSection(view.beats)),
              ),
          ],
        ),
      ),
      if (!_following)
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: AppButton.text(
            label: context.l10n.explainReturnToCurrent,
            onPressed: () {
              setState(() => _following = true);
              _scrollTo(_boardState.focus, force: true);
            },
          ),
        ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (_viewport != constraints.biggest) {
              _viewport = constraints.biggest;
              _scrolledTo = null;
              if (_following) _scrollTo(_boardState.focus, force: true);
            }
            return NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (notification.direction != ScrollDirection.idle &&
                    _following) {
                  setState(() => _following = false);
                }
                return false;
              },
              child: SingleChildScrollView(
                key: const ValueKey('explain-board-scroll'),
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xxl,
                  0,
                  AppSpacing.xxl,
                  AppSpacing.l,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _board!,
                    const SizedBox(height: AppSpacing.xl),
                    if (_help == null) ...[
                      const SizedBox(height: AppSpacing.l),
                      _caption(context, current, status, view),
                      if (view.error != null)
                        AppCallout.banner(
                          tone: AppTone.hint,
                          icon: AppIcons.offline,
                          message: context.l10n.errorMessage(view.error!),
                          actionLabel: context.l10n.commonRetry,
                          onAction: _controller.retry,
                        ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
      if (_help == null && status != ExplainStatus.playing)
        _controls(context, view, status, problem, current),
      if (!wide && _help == null)
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.l,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            context.l10n.tutorAiGeneratedFooter,
            style: context.textStyles.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
    ],
  );

  GlobalKey _anchor(String id) => _anchors.putIfAbsent(id, GlobalKey.new);

  Widget _boardOf(BuildContext context, BoardState state) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < state.cards.length; i++) ...[
        if (i > 0) const SizedBox(height: AppSpacing.xl),
        KeyedSubtree(
          key: _anchor('card:${state.cards[i].id}'),
          child: AppBoardCard(
            tone: AppTone.neutral,
            plain: true,
            manuscript: true,
            title: state.cards[i].title,
            children: [
              for (final line in state.cards[i].lines)
                KeyedSubtree(
                  key: _anchor('line:${line.id}'),
                  child: AppBoardLine(
                    content: line.content,
                    quiet: true,
                    manuscript: true,
                    writing: _writing[line.id],
                    showPen:
                        MediaQuery.disableAnimationsOf(context) &&
                        line.id == state.focus,
                    formula: line.kind == BoardLineKind.formula,
                    highlighted: line.id == state.highlighted,
                    spoken: state.spoken.contains(line.id),
                    underlined: line.underlined,
                    circled: line.circled,
                    activeLabel: context.l10n.explainSpeaking,
                  ),
                ),
            ],
          ),
        ),
      ],
    ],
  );

  /// 只在跟随模式滚动；学生翻看前文时留在原处。窗口重排后重新解析当前锚点。
  void _scrollTo(String? focus, {bool force = false}) {
    if (focus == null || (!force && (!_following || focus == _scrolledTo))) {
      return;
    }
    final motion = context.motion(AppMotion.normal);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_following) return;
      final target =
          (_anchors['line:$focus'] ?? _anchors['card:$focus'])?.currentContext;
      if (target == null) return;
      _scrolledTo = focus;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignment: _scrollAlignment,
          duration: motion,
          curve: AppMotion.standard,
        ),
      );
    });
  }

  Widget _caption(
    BuildContext context,
    BeatBlock current,
    ExplainStatus status,
    ExplainViewState view,
  ) {
    final l10n = context.l10n;
    final style = context.textStyles.bodyLarge?.copyWith(
      fontWeight: FontWeight.w400,
      fontFamily: AppTypography.lessonFontFamily,
      height: 1.9,
    );
    final instant = MediaQuery.disableAnimationsOf(context);
    final Widget content;
    if (status == ExplainStatus.finished) {
      content = Text(l10n.explainFinished, style: style);
    } else if (status == ExplainStatus.waiting) {
      final broken = view.error != null;
      content = AiStatusLine(
        label: broken ? l10n.explainInterrupted : l10n.explainThinkingNext,
        running: !broken,
        doneIcon: AppIcons.offline,
        style: style,
        sparkleSize: AppIconSizes.m,
      );
    } else {
      content = MathText(
        instant ? current.say : explainCaption(current.say, _playback.chars),
        style: style,
      );
    }
    return Semantics(
      key: const ValueKey('explain-playback-state'),
      container: true,
      explicitChildNodes: true,
      value: l10n.explainProgress(
        math.min(_playback.beat + 1, view.beats.length),
        view.beats.length,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status == ExplainStatus.paused)
            Text(
              status == ExplainStatus.paused
                  ? l10n.explainPaused
                  : l10n.explainSpeaking,
              style: context.textStyles.labelMedium?.copyWith(
                color: context.colors.primary,
              ),
            ),
          const SizedBox(height: AppSpacing.m),
          Semantics(
            container: true,
            liveRegion: true,
            label:
                status == ExplainStatus.playing ||
                    status == ExplainStatus.paused
                ? current.say
                : null,
            child: ExcludeSemantics(child: content),
          ),
        ],
      ),
    );
  }

  BoardLine? get _currentLine {
    final focus = _boardState.focus;
    if (focus == null) return null;
    return _boardState.line(focus);
  }

  Widget _controls(
    BuildContext context,
    ExplainViewState view,
    ExplainStatus status,
    Problem? problem,
    BeatBlock current,
  ) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.l,
      vertical: AppSpacing.s,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.s,
          children: [
            AppIconButton(
              icon: AppIcons.chevronLeft,
              tooltip: context.l10n.explainPrevious,
              onPressed: () => _jump(_playback.previous()),
            ),
            AppButton.text(
              icon: AppIcons.retry,
              label: status == ExplainStatus.finished
                  ? context.l10n.explainReplay
                  : context.l10n.explainReplaySegment,
              onPressed: () => status == ExplainStatus.finished
                  ? _togglePlayback(true)
                  : _replaySegment(view.beats),
            ),
            AppIconButton(
              icon: AppIcons.chevronRight,
              tooltip: context.l10n.explainNext,
              onPressed: () => _jump(_playback.next(view.beats)),
            ),
            AppButton.text(
              icon: AppIcons.hint,
              label: context.l10n.explainHelpLine,
              onPressed: _currentLine == null
                  ? null
                  : () => _explainLine(problem, current),
            ),
          ],
        ),
      ],
    ),
  );

  Future<void> _showProblem(Problem problem) async {
    _pausedByLifecycle = false;
    _update(_playback.copyWith(paused: true));
    await showAppDialog<void>(
      context: context,
      builder: (context) => AppDialog(
        title: context.l10n.explainProblem,
        maxWidth: AppSizes.dialogWide,
        content: SingleChildScrollView(child: ProblemView(problem: problem)),
        actions: [
          AppButton.text(
            label: context.l10n.commonClose,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  void _explainLine(Problem? problem, BeatBlock current) {
    final line = _currentLine;
    if (line == null) return;
    _pausedByLifecycle = false;
    _update(_playback.copyWith(paused: true));
    final background = [
      if (problem != null) problem.publicText,
      explainCaption(current.say, _playback.chars),
      for (final card in _boardState.cards) ...[
        card.title,
        for (final item in card.lines)
          item.kind == BoardLineKind.formula
              ? '\$\$${item.content}\$\$'
              : item.content,
      ],
    ].join('\n');
    setState(
      () => _help = (
        id: newId(),
        key: GlobalKey(debugLabel: 'explain-help'),
        line: line,
        selection: AskSelection(
          text: line.kind == BoardLineKind.formula
              ? '\$\$${line.content}\$\$'
              : line.content,
          contextText: String.fromCharCodes(background.runes.take(6000)),
          source: AppRoutes.explain(widget.sessionId),
        ),
      ),
    );
  }

  void _closeHelp() => setState(() => _help = null);

  Widget _helpPane(BuildContext context) {
    final help = _help!;
    return ProviderScope(
      // 横竖屏和键盘重排时保留答疑面板、输入草稿及同一条事件流。
      key: help.key,
      overrides: [
        askSelectionProvider(help.id).overrideWithValue(help.selection),
        askArchiveOriginProvider(help.id).overrideWithValue({
          'route': AppRoutes.explain(widget.sessionId),
          'contentId': help.line.id,
        }),
      ],
      child: AskPage(
        sessionId: help.id,
        initialQuestion: context.l10n.explainHelpQuestion,
        onClose: _closeHelp,
        panelTitle: context.l10n.explainHelpLine,
        preview: Padding(
          padding: AppInsets.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l10n.explainHelpLine,
                style: context.textStyles.labelMedium,
              ),
              const SizedBox(height: AppSpacing.s),
              if (help.line.kind == BoardLineKind.formula)
                MathLine(
                  help.line.content,
                  style: context.textStyles.titleLarge?.copyWith(
                    fontWeight: FontWeight.w400,
                  ),
                )
              else
                MathText(
                  help.line.content,
                  style: context.textStyles.bodyLarge,
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _replaySegment(List<BeatBlock> beats) {
    final focus = _boardState.focus;
    final card = _boardState.cards
        .where(
          (card) =>
              card.id == focus || card.lines.any((line) => line.id == focus),
        )
        .firstOrNull;
    final start = card == null
        ? -1
        : beats.indexWhere(
            (beat) => beat.acts.any(
              (act) => act.act == BoardActKind.card && act.card == card.id,
            ),
          );
    _jump(_playback.at(start < 0 ? _playback.beat : start));
  }

  static String _speedLabel(double speed) => speed == speed.roundToDouble()
      ? speed.toInt().toString()
      : speed.toString();
}
