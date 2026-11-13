import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/platform/speech_engine.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../design_system/widgets/board_writing.dart'
    show BoardWriteProgress;
import '../../../l10n/l10n.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../ask/domain/ask_models.dart';
import '../../ask/presentation/ask_controller.dart';
import '../../ask/presentation/ask_page.dart';
import '../domain/explain_board.dart';
import '../domain/explain_playback.dart';
import '../domain/explain_speech.dart';
import '../domain/tutor_block.dart';
import 'explain_controller.dart';
import 'explain_narrator.dart';
import 'tutor_controller.dart';

/// 板书讲解（docs/product/features/explain.md「页面」）：宽窗三区——左边题目（讲到的条件在原话上
/// 同步标出来）、右边解题步骤、底部固定的字幕区（这句话 + 播放控制）；窄窗上中下。
/// 有语音时语音的进度就是时钟（「语音讲解」）。教学内容与动作由 ExplainController 接收；
/// 布局、播放、语音与求助都不改学情。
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
  late final ExplainNarrator _narrator;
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

  // ---------------------------------------------------------------- 语音

  /// 这次观看开不开语音：进来时按规则定（[explainVoiceOnEntry]），学生点喇叭改。null：还没定。
  bool? _voiceOn;

  /// 进来时是安静时段 / 读屏关掉的：这次手动开关只管这一次，不记住。
  bool _voiceForcedOff = false;

  /// 设备能不能念中文（null：还在问）。
  bool? _voiceAvailable;

  /// 这次观看里念出过错：转成静音，不再试。
  bool _voiceBroken = false;

  /// 语音念到哪了：开着语音时它就是时钟。
  Narration? _narration;

  bool get _voiceMode =>
      (_voiceOn ?? false) &&
      _voiceAvailable == true &&
      !_voiceBroken &&
      ref.read(parentSettingsProvider).soundAllowed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 主题、字号与窗口变化后重排，缓存不能保留旧字体或旧宽度。
    _board = null;
    _boardKey = null;
    _scrolledTo = null;
    if (_voiceOn == null) {
      final parent = ref.read(parentSettingsProvider);
      final remembered = ref.read(preferencesProvider).explainVoice;
      final quiet = const QuietHours().contains(ref.read(clockProvider).now());
      final screenReader = MediaQuery.accessibleNavigationOf(context);
      _voiceOn = explainVoiceOnEntry(
        parentAllows: parent.soundAllowed,
        remembered: remembered,
        quietHours: quiet,
        screenReader: screenReader,
      );
      _voiceForcedOff =
          parent.soundAllowed && remembered && (quiet || screenReader);
    }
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
    final engine = ref.read(speechEngineProvider);
    _narrator = ExplainNarrator(
      engine,
      onProgress: _onNarration,
      onFailed: _onVoiceFailed,
    );
    _playback = _playback.at(_controller.resumeBeat);
    WidgetsBinding.instance.addObserver(this);
    unawaited(
      engine.available().then((available) {
        if (!mounted) return;
        setState(() => _voiceAvailable = available);
        _syncSpeech();
      }),
    );
    // 再进来时拍已经在了，不会有“新的一拍到了”来叫醒播放
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncTicker();
      _syncSpeech();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _narrator.dispose();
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
    final after = before.advance(
      step > _maxStep ? _maxStep : step,
      view.beats,
      narration: _clockNarration,
    );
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
    if (changed) _syncSpeech();
  }

  /// 给时钟的语音进度。开着语音时总要给一个：这一拍还没开口时给上一拍的，状态机当作这一拍还没念，
  /// 不会自己走到下一句。
  Narration? get _clockNarration {
    if (!_voiceMode) return null;
    return _narration ?? Narration(beat: -1, tracking: _narrator.tracking);
  }

  /// 学生按了控制：换位置、换倍速、暂停 / 继续。换了位置，上一句的语音作废；换了语速，按新语速重念。
  void _update(ExplainPlayback next) {
    if (!mounted) return;
    if (next.beat != _playback.beat || next.position < _playback.position) {
      _narration = null;
      _narrator.stop();
    } else if (next.speed != _playback.speed) {
      _narrator.stop();
    }
    _refreshWriting(_view.beats, next);
    setState(() => _playback = next);
    _syncTicker();
    _syncSpeech();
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

  /// 该念的时候念：开着语音、正在播、没在求助。正在念这一拍或这一拍念完了就不动；
  /// 否则从这句里最近的标点处念起（暂停后继续、换语速、打开语音都走这里）。
  void _syncSpeech() {
    if (!mounted) return;
    final view = _view;
    final beats = view.beats;
    final status = _playback.status(beats, complete: view.complete);
    if (!_voiceMode ||
        status != ExplainStatus.playing ||
        _help != null ||
        beats.isEmpty) {
      if (_narrator.speaking != null) _narrator.stop();
      return;
    }
    final beat = math.min(_playback.beat, beats.length - 1);
    final heard = _narration;
    if (_narrator.speaking == beat ||
        (heard != null && heard.beat == beat && heard.done)) {
      return;
    }
    final say = beats[beat].say;
    _narrator.speak(
      beat,
      say,
      from: explainResumeFrom(say, _playback.chars),
      speed: _playback.speed,
    );
  }

  void _onNarration(Narration narration) {
    if (!mounted) return;
    _narration = narration;
    _syncTicker();
  }

  /// 念不了（没有中文语音、合成出错、没有回音）：这次转成静音接着播，提示一次。
  void _onVoiceFailed() {
    if (!mounted) return;
    final wasOn = _voiceMode;
    setState(() {
      _voiceBroken = true;
      _narration = null;
    });
    if (wasOn) {
      showAppToast(
        context,
        context.l10n.explainVoiceUnavailable,
        tone: AppTone.hint,
        icon: AppIcons.sound,
      );
    }
    _syncTicker();
  }

  void _toggleVoice() {
    final l10n = context.l10n;
    if (!ref.read(parentSettingsProvider).soundAllowed) {
      showAppToast(
        context,
        l10n.explainVoiceParentOff,
        tone: AppTone.hint,
        icon: AppIcons.sound,
      );
      return;
    }
    if (_voiceAvailable == false || _voiceBroken) {
      showAppToast(
        context,
        l10n.explainVoiceUnavailable,
        tone: AppTone.hint,
        icon: AppIcons.sound,
      );
      return;
    }
    final on = !(_voiceOn ?? false);
    setState(() => _voiceOn = on);
    if (!_voiceForcedOff) {
      unawaited(
        ref
            .read(preferencesProvider.notifier)
            .update((p) => p.copyWith(explainVoice: on)),
      );
    }
    if (!on) {
      _narration = null;
      _narrator.stop();
    }
    _syncTicker();
    _syncSpeech();
  }

  /// 跳到别处：跳过去就接着播，不停在一拍的开头。
  void _jump(ExplainPlayback target) {
    if (_help != null) return;
    _pausedByLifecycle = false;
    _update(target.copyWith(paused: false));
  }

  void _jumpToCard(BoardCard card) {
    final beats = _view.beats;
    var beat = ExplainBoard.beatOfCard(beats, card.id);
    if (beat < 0 && card.lines.isNotEmpty) {
      beat = ExplainBoard.beatOfLine(beats, card.lines.first.id);
    }
    if (beat >= 0) _jump(_playback.at(beat));
  }

  void _jumpToLine(String line) {
    final beat = ExplainBoard.beatOfLine(_view.beats, line);
    if (beat >= 0) _jump(_playback.at(beat));
  }

  void _togglePlayback(bool finished) {
    _pausedByLifecycle = false;
    _update(finished ? _playback.restart() : _playback.togglePaused());
  }

  // ---------------------------------------------------------------- 界面

  @override
  Widget build(BuildContext context) {
    final provider = _provider;
    final view = ref.watch(provider);
    ref.listen(provider, (_, _) {
      _syncTicker();
      _syncSpeech();
    });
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
        _narration = null;
        _narrator.stop();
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
    return AppReadingScope(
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
    );
  }

  BeatBlock _currentBeat(ExplainViewState view) =>
      view.beats[math.min(_playback.beat, view.beats.length - 1)];

  /// 顶栏：返回；右边「解释这一行」和「⋯」（查看原题、再看一遍）。播放控制都在字幕区。
  Widget _toolbar(
    BuildContext context,
    ExplainViewState view,
    Problem? problem,
  ) {
    final l10n = context.l10n;
    return Row(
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
        const Spacer(),
        if (view.beats.isEmpty)
          Flexible(
            child: Text(
              l10n.explainTitle,
              overflow: TextOverflow.ellipsis,
              style: context.textStyles.labelLarge,
            ),
          )
        else ...[
          if (_help == null && _currentLine != null)
            Flexible(
              child: AppButton.text(
                onPressed: () => _explainLine(problem, _currentBeat(view)),
                child: AppLessonPill(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.hint,
                        size: AppIconSizes.s,
                        color: context.appColors.brandFill,
                      ),
                      const SizedBox(width: AppSpacing.s),
                      Flexible(
                        child: Text(
                          l10n.explainHelpLine,
                          overflow: TextOverflow.ellipsis,
                          style: context.textStyles.labelLarge,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(width: AppSpacing.s),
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
                value: 'replay',
                label: l10n.explainReplay,
                icon: AppIcons.retry,
              ),
            ],
            onSelected: (value) {
              if (value == 'problem' && problem != null) {
                _showProblem(problem);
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
      ],
    );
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
    // 题目上的标注：只有正在讲的这一句里、已经讲到的（讲完一句就淡出）；播完了不留
    final marks = [
      if (status != ExplainStatus.finished)
        for (final mark in ExplainBoard.problemMarks(
          beats,
          beat: beat,
          chars: _playback.chars,
        ))
          (quote: mark.quote, option: mark.option),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth >= AppBreakpoints.expanded &&
            constraints.maxWidth >=
                context.scaled(AppSizes.explainSpreadMinWidth);
        final board = _boardView(context, view, wide: wide);
        final dock = _help == null
            ? _dock(
                context,
                view,
                status,
                current,
                maxCaption:
                    constraints.maxHeight * AppSizes.explainCaptionMaxShare,
                compact: constraints.maxWidth < AppBreakpoints.medium,
              )
            : null;
        if (wide) {
          return Column(
            key: const ValueKey('explain-side-by-side'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: AppSizes.explainQuestionFlex,
                      child: _help == null
                          ? _problemPane(context, problem, marks)
                          : Column(
                              children: [
                                SizedBox(
                                  height:
                                      constraints.maxHeight *
                                      AppSizes.explainQuestionStackShare,
                                  child: _problemPane(context, problem, marks),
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
                ),
              ),
              ?dock,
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
                child: _problemPane(context, problem, marks, footer: false),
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
            ?dock,
          ],
        );
      },
    );
  }

  Widget _problemPane(
    BuildContext context,
    Problem? problem,
    List<({String quote, String? option})> marks, {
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
                  marks: marks,
                ),
        ),
      ),
      if (footer) _aiFooter(context),
    ],
  );

  Widget _aiFooter(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.l),
    child: Text(
      context.l10n.tutorAiGeneratedFooter,
      style: context.textStyles.labelSmall?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );

  Widget _boardView(
    BuildContext context,
    ExplainViewState view, {
    required bool wide,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xxl,
          wide ? AppSpacing.xxl : AppSpacing.l,
          AppSpacing.l,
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
            if (!_following)
              AppButton.text(
                label: context.l10n.explainReturnToCurrent,
                onPressed: () {
                  setState(() => _following = true);
                  _scrollTo(_boardState.focus, force: true);
                },
              ),
          ],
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
                    if (view.error != null && _help == null) ...[
                      const SizedBox(height: AppSpacing.xl),
                      AppCallout.banner(
                        tone: AppTone.hint,
                        icon: AppIcons.offline,
                        message: context.l10n.errorMessage(view.error!),
                        actionLabel: context.l10n.commonRetry,
                        onAction: _controller.retry,
                      ),
                    ],
                    if (!wide && _help == null) ...[
                      const SizedBox(height: AppSpacing.l),
                      _aiFooter(context),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ],
  );

  GlobalKey _anchor(String id) => _anchors.putIfAbsent(id, GlobalKey.new);

  Widget _boardOf(BuildContext context, BoardState state) {
    final l10n = context.l10n;
    final focus = state.focus;
    return Column(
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
              active:
                  state.cards[i].id == focus ||
                  state.cards[i].lines.any((line) => line.id == focus),
              onTitleTap: () => _jumpToCard(state.cards[i]),
              tapHint: l10n.explainJumpHere,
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
                      activeLabel: l10n.explainSpeaking,
                      onTap: () => _jumpToLine(line.id),
                      tapHint: l10n.explainJumpHere,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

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

  /// 底部的字幕区：正在讲的这一整句（讲到的正文色，没讲到的次要色）+ 播放控制。
  /// [compact]：窄窗，控制收成一行（重听只留图标、语速只写倍数）；[maxCaption]：这句话最多占多高。
  Widget _dock(
    BuildContext context,
    ExplainViewState view,
    ExplainStatus status,
    BeatBlock current, {
    required double maxCaption,
    required bool compact,
  }) {
    final l10n = context.l10n;
    final style = context.textStyles.bodyLarge;
    final Widget caption;
    final String announce;
    var progress = 0.0;
    if (status == ExplainStatus.finished) {
      announce = l10n.explainFinished;
      caption = Text(announce, style: style);
    } else if (status == ExplainStatus.waiting) {
      final broken = view.error != null;
      announce = broken ? l10n.explainInterrupted : l10n.explainThinkingNext;
      caption = AiStatusLine(
        label: announce,
        running: !broken,
        doneIcon: AppIcons.offline,
        style: style,
        sparkleSize: AppIconSizes.m,
      );
    } else {
      final say = current.say;
      announce = say;
      final spoken = MediaQuery.disableAnimationsOf(context)
          ? say.length
          : explainSpokenSplit(say, _playback.chars);
      progress = say.isEmpty ? 0 : spoken / say.length;
      caption = AppLessonCaption(text: say, spokenUpTo: spoken, style: style);
    }
    return AppLessonDock(
      maxCaptionHeight: maxCaption,
      captionProgress: progress,
      caption: Semantics(
        key: const ValueKey('explain-playback-state'),
        container: true,
        explicitChildNodes: true,
        value: l10n.explainProgress(
          math.min(_playback.beat + 1, view.beats.length),
          view.beats.length,
        ),
        child: Semantics(
          container: true,
          liveRegion: true,
          label: announce,
          child: ExcludeSemantics(child: caption),
        ),
      ),
      controls: _controls(context, view, status, compact: compact),
    );
  }

  Widget _controls(
    BuildContext context,
    ExplainViewState view,
    ExplainStatus status, {
    required bool compact,
  }) {
    final l10n = context.l10n;
    final beats = view.beats;
    final finished = status == ExplainStatus.finished;
    final paused = _playback.paused && !finished;
    void replaySentence() =>
        _jump(_playback.at(math.min(_playback.beat, beats.length - 1)));
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: compact ? AppSpacing.s : AppSpacing.m,
      runSpacing: AppSpacing.s,
      children: [
        if (compact)
          AppIconButton(
            icon: AppIcons.retry,
            tooltip: l10n.explainReplaySentence,
            onPressed: replaySentence,
          )
        else
          AppButton.text(
            icon: AppIcons.retry,
            label: l10n.explainReplaySentence,
            onPressed: replaySentence,
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconButton(
              icon: AppIcons.chevronLeft,
              tooltip: l10n.explainPrevious,
              onPressed: () => _jump(_playback.previousSection(beats)),
            ),
            const SizedBox(width: AppSpacing.s),
            AppIconButton(
              kind: AppIconButtonKind.filled,
              size: AppButtonSize.large,
              icon: finished
                  ? AppIcons.retry
                  : paused
                  ? AppIcons.play
                  : AppIcons.pause,
              tooltip: finished
                  ? l10n.explainReplay
                  : paused
                  ? l10n.explainResume
                  : l10n.explainPause,
              onPressed: () => _togglePlayback(finished),
            ),
            const SizedBox(width: AppSpacing.s),
            AppIconButton(
              icon: AppIcons.chevronRight,
              tooltip: l10n.explainNext,
              onPressed: () => _jump(_playback.skipSection(beats)),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconButton(
              icon: AppIcons.sound,
              selected: _voiceMode,
              tooltip: _voiceMode ? l10n.explainVoiceOff : l10n.explainVoiceOn,
              onPressed: _toggleVoice,
            ),
            const SizedBox(width: AppSpacing.s),
            AppMenuButton<double>(
              tooltip: l10n.explainSpeedTooltip,
              items: [
                for (final speed in explainSpeeds)
                  AppMenuItem(
                    value: speed,
                    label: l10n.explainSpeedValue(_speedLabel(speed)),
                    icon: speed == _playback.speed ? AppIcons.check : null,
                  ),
              ],
              onSelected: (speed) => _update(_playback.copyWith(speed: speed)),
              child: AppChip(
                compact: true,
                label: _playback.speed == 1 && !compact
                    ? l10n.explainStandardSpeed
                    : l10n.explainSpeedValue(_speedLabel(_playback.speed)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  BoardLine? get _currentLine {
    final focus = _boardState.focus;
    if (focus == null) return null;
    return _boardState.line(focus);
  }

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
      current.say,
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
    _syncSpeech();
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

  static String _speedLabel(double speed) => speed == speed.roundToDouble()
      ? speed.toInt().toString()
      : speed.toString();
}
