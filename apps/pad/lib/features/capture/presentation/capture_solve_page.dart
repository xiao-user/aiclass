import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/ink/ink_reading.dart';
import '../../../shared/ink/scratchpad_layer.dart';
import '../../mistakes/mistakes.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';
import '../domain/capture_models.dart';
import 'capture_flow_controller.dart';
import 'widgets/page_regions_view.dart';
import 'widgets/recognition_card.dart';

/// 拍题讲题页（docs/product/features/capture.md「拍题讲题页」）：拍完直接进来的一个页面。
///
/// 布局和练习的做题页一样：上面是题号条，左边是矫正后的整页（切好的题用框标出，点框 = 选中这道题），
/// 右边是识别结果和讲题。选中一道题就开始讲它，不用再确认；每道题的对话、进度、草稿纸各自保留，
/// 来回切换不丢，切走的题里 AI 还在回复就继续回复完。
class CaptureSolvePage extends ConsumerStatefulWidget {
  const CaptureSolvePage({super.key});

  @override
  ConsumerState<CaptureSolvePage> createState() => _CaptureSolvePageState();
}

/// 一道题讲到哪了：没讲完（含还没开始）/ 讲完了 / 学生结束了。
enum _Progress { open, done, ended }

class _CaptureSolvePageState extends ConsumerState<CaptureSolvePage> {
  /// 竖屏 / 窄窗里，整页图最多占窗口高度的多少。
  static const _portraitImageShare = 0.38;

  /// 竖屏 / 窄窗里，整页图上面那一行按钮的高度（字号放大时会更高，这里按放大后的算）。
  static const _pageHeaderHeight = 56.0;

  /// 竖屏 / 窄窗里，对话区至少留多高：进度条一行、能看见几行对话，
  /// 再加上让开左下角草稿纸按钮的 [AppSizes.fabClearance]。窗口矮的时候整页图让着它。
  static const _talkMinHeight = 260.0;
  static const _pageMinHeight = 120.0;

  /// 当前选中的题（识别出来之前没有题号条，这个值不会被用到）。
  int _selected = 0;

  /// 每道题的讲题会话，选中过才有。切走以后会话还在，对话和进度都保留。
  final _sessionIds = <int, String>{};

  /// 每道题自己的一张草稿纸，和会话同生同灭。
  final _scratches = <int, SessionScratch>{};

  /// 正在建会话的题：同一道题不重复建。
  final _starting = <int>{};

  /// 学生手动存入错题本的题。
  final _saved = <int>{};

  /// 已经让网关备过课的题（后一题）。
  final _prefetched = <int>{};
  final _replied = <int>{};
  int _bindingGeneration = 0;
  bool _pageRetryFailed = false;

  /// 草稿纸弹层开着没有：放在这里，旋转、窗口尺寸切换（页面结构跟着变）时不丢。
  bool _scratchOpen = false;

  /// 学生手动展开 / 收起整页图的结果；为空时用默认值：窄窗默认收起，给讲题腾地方。
  bool? _imageCollapsedByStudent;
  late final VoidCallback _releaseSource;

  @override
  void initState() {
    super.initState();
    _releaseSource = ref.read(captureFlowProvider.notifier).retainSource();
    // 页面打开时识别可能已经结束（模拟服务很快）：第 1 题马上开讲
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startSelected();
    });
  }

  @override
  void dispose() {
    _releaseSource();
    for (final scratch in _scratches.values) {
      scratch.dispose();
    }
    super.dispose();
  }

  void _onFlowChanged(CaptureFlowState? previous, CaptureFlowState next) {
    if (previous != null && next.resultEpoch > previous.resultEpoch) {
      _bindingGeneration++;
      for (final scratch in _scratches.values) {
        scratch.dispose();
      }
      setState(() {
        _sessionIds.clear();
        _scratches.clear();
        _starting.clear();
        _saved.clear();
        _prefetched.clear();
        _replied.clear();
        _selected = 0;
        _scratchOpen = false;
        _pageRetryFailed = false;
      });
      if (next.recognized.isNotEmpty) unawaited(_ensureSession(0));
      return;
    }
    // 首题自动开讲；后到的题只追加，不改变当前会话和选中。
    if (next.recognized.isNotEmpty && (previous?.recognized.isEmpty ?? true)) {
      _startSelected();
    }
    if (next.recognized.length > (previous?.recognized.length ?? 0)) {
      _prefetchReady();
    }
    for (final entry in _sessionIds.entries) {
      final i = entry.key;
      if (i >= next.recognized.length) continue;
      final path = next.recognized[i].problem.imagePath;
      final oldPath = previous != null && i < previous.recognized.length
          ? previous.recognized[i].problem.imagePath
          : null;
      if (oldPath == null && path != null) {
        ref
            .read(tutorControllerProvider(entry.value).notifier)
            .attachProblemImage(path);
      }
    }
  }

  void _startSelected() {
    final count = ref.read(captureFlowProvider).recognized.length;
    if (count == 0) return;
    unawaited(_ensureSession(_selected.clamp(0, count - 1)));
  }

  /// 选中第 [index] 道题（点题号条、点页面上的框、「下一题」）。没讲过就马上开讲。
  void _select(int index, {required String via}) {
    if (index == _selected) return;
    final count = ref.read(captureFlowProvider).recognized.length;
    if (index < 0 || index >= count) return;
    setState(() {
      _selected = index;
      // 每道题有自己的一张纸：切题时弹层收起
      _scratchOpen = false;
    });
    ref.read(analyticsProvider).track('question_switch', {
      'problem_count': count,
      'index': index,
      'via': via,
    });
    unawaited(_ensureSession(index));
  }

  /// 第 [index] 道题还没有讲题会话就建一个（第一次选中，或「重新讲」之后）。
  Future<void> _ensureSession(int index) async {
    if (_sessionIds.containsKey(index) || !_starting.add(index)) return;
    // await 之后页面可能已关闭，ref 就不能再用了，所以先取好
    final generation = _bindingGeneration;
    final flow = ref.read(captureFlowProvider.notifier);
    final store = ref.read(tutorSessionRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    try {
      // 整页第一次选中这道题：从整页里裁出它的图，错题本保存、复习时看
      final chosen = await flow.choose(index);
      if (!mounted || generation != _bindingGeneration || chosen == null) {
        return;
      }
      final session = await store.create(chosen.problem);
      if (!mounted || generation != _bindingGeneration) return;
      analytics.track('capture_to_tutor', {'problem_id': chosen.problem.id});
      setState(() {
        _sessionIds[index] = session.id;
        _scratches[index] = SessionScratch(store, session.id);
      });
      // choose/create 等待期间可能刚好完成了补裁。
      final latest = ref.read(captureFlowProvider).recognized;
      final path = index < latest.length
          ? latest[index].problem.imagePath
          : null;
      if (path != null) {
        // 先让页面订阅新会话，避免仅 read 的 autoDispose 控制器在下一帧前销毁。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              generation != _bindingGeneration ||
              _sessionIds[index] != session.id) {
            return;
          }
          ref
              .read(tutorControllerProvider(session.id).notifier)
              .attachProblemImage(path);
        });
      }
    } finally {
      if (generation == _bindingGeneration) _starting.remove(index);
    }
  }

  /// 仅当前一题首段已到时备下一题；下一题晚到也补一次。
  void _prefetchReady() {
    final flow = ref.read(captureFlowProvider);
    final grade = flow.grade;
    if (grade == null) return;
    for (var k = 1; k < flow.recognized.length; k++) {
      if (_replied.contains(k - 1) && _prefetched.add(k)) {
        ref.read(prepareTutorProvider)(flow.recognized[k].problem, grade);
      }
    }
  }

  Future<void> _retryPage() async {
    final l10n = context.l10n;
    final confirmed = await showAppConfirm(
      context: context,
      title: l10n.solveRetryPage,
      message: l10n.solveRetryPageConfirm,
      confirmLabel: l10n.solveRetryPage,
      cancelLabel: l10n.commonCancel,
    );
    if (!confirmed || !mounted) return;
    final flow = ref.read(captureFlowProvider);
    if (flow.retryingPage ||
        flow.streamStatus != CaptureStreamStatus.interrupted) {
      return;
    }
    for (final id in _sessionIds.values) {
      ref.read(tutorControllerProvider(id).notifier).stop();
    }
    setState(() => _pageRetryFailed = false);
    final success = await ref.read(captureFlowProvider.notifier).retryPage();
    if (mounted) setState(() => _pageRetryFailed = !success);
  }

  /// 改识别出的题干：原来那次讲题标为已结束，用改好的题目重新开讲。
  Future<void> _edit(int index) async {
    final flow = ref.read(captureFlowProvider.notifier);
    final problems = ref.read(captureFlowProvider).recognized;
    if (index >= problems.length) return;
    final stem = await showEditStemDialog(
      context,
      problems[index].problem.stem,
    );
    if (stem == null || !mounted) return;
    flow.editStem(index, stem);
    // 已经存进错题本的是改之前的文字：改过以后可以再存一次
    _saved.remove(index);
    await _restart(index);
  }

  /// 用现在的题目重新讲第 [index] 道题：原来那次标为已结束（不进「继续上次」），换一张新的草稿纸。
  Future<void> _restart(int index) async {
    final id = _sessionIds[index];
    if (id != null) {
      await ref.read(tutorControllerProvider(id).notifier).abandon();
      if (!mounted) return;
    }
    setState(() {
      _sessionIds.remove(index);
      _scratches.remove(index)?.dispose();
      if (index == _selected) _scratchOpen = false;
    });
    await _ensureSession(index);
  }

  /// 直接把这道题存入错题本（不等讲完）。
  Future<void> _saveMistake(int index) async {
    if (_saved.contains(index)) return;
    final problems = ref.read(captureFlowProvider).recognized;
    if (index >= problems.length) return;
    final problem = problems[index].problem;
    final sessionId = _sessionIds[index];
    final now = ref.read(clockProvider).now();
    final repository = ref.read(mistakeRepositoryProvider);
    final sessions = ref.read(tutorSessionRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final toaster = AppToaster.of(context);
    final message = context.l10n.solveSavedMistake;
    setState(() => _saved.add(index));
    final all = await repository.getAll();
    final existing = all
        .where((e) => e.sessionId == sessionId && sessionId != null)
        .firstOrNull;
    final entry =
        existing ??
        MistakeEntry(
          // 同一会话的手动收藏与自动入本共用 ID，避免同时完成时重复写入。
          id: sessionId == null ? newId() : 'tutor:$sessionId',
          problem: problem,
          source: MistakeSource.manual,
          sessionId: sessionId,
          knowledgePointIds: problem.knowledgePointIds,
          createdAt: now,
          review: const ReviewScheduler().initial(now),
        );
    await repository.save(entry);
    final session = sessionId == null ? null : await sessions.get(sessionId);
    if (session?.outcome case final outcome?) {
      final latest = await repository.getById(entry.id) ?? entry;
      await repository.save(MistakeRules.enrich(latest, outcome));
    }
    analytics.track('mistake_add', {'source': 'manual'});
    if (mounted) showAppToastOn(toaster, message, tone: AppTone.success);
  }

  Future<void> _confirmEnd(String sessionId) async {
    if (!await confirmEndTutor(context)) return;
    if (!mounted) return;
    // 只结束这一道：留在页面上，对话还能翻看，学生可以切到别的题
    await ref.read(tutorControllerProvider(sessionId).notifier).abandon();
  }

  void _exit() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  /// 重拍：回到相机页（照片丢掉，流程重新开始）。
  void _retake() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.capture);
    }
  }

  /// 整页切错了：用同一张照片改成单题模式，手动框出这一道。
  void _recrop() {
    ref.read(captureFlowProvider.notifier).recropAsSingle();
    // 替换掉自己：框题页确认后又是一个新的拍题讲题页，返回时直接回到相机
    context.pushReplacement(AppRoutes.crop);
  }

  void _retryRecognition() {
    unawaited(ref.read(captureFlowProvider.notifier).recognize());
  }

  static _Progress _progressOf(TutorViewState vm) {
    final session = vm.session;
    if (session == null) return _Progress.open;
    if (session.outcome != null) return _Progress.done;
    return session.abandoned ? _Progress.ended : _Progress.open;
  }

  /// 第 [from] 道题之后，下一道还没讲的题（往后找，到头了从第一道找起）；都讲过了返回 null。
  static int? _nextOpen(int from, int count, Map<int, _Progress> progress) {
    for (var step = 1; step < count; step++) {
      final index = (from + step) % count;
      if ((progress[index] ?? _Progress.open) == _Progress.open) return index;
    }
    return null;
  }

  static String _name(
    AppLocalizations l10n,
    RecognizedProblem problem,
    int index,
  ) {
    final label = problem.label;
    return label == null
        ? l10n.solveQuestionUnnumbered(index + 1)
        : l10n.solveQuestionName(label);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final flow = ref.watch(captureFlowProvider);
    ref.listen(captureFlowProvider, _onFlowChanged);

    final bytes = flow.displayPageBytes;
    final size = flow.pageSize;
    final back = AppIconButton(
      tooltip: l10n.commonBack,
      onPressed: _exit,
      icon: AppIcons.arrowBack,
    );
    // 没有流程数据（直接打开地址、流程被重置）
    if (bytes == null || size == null) {
      return AppScaffold(
        leading: back,
        body: EmptyView(
          icon: AppIcons.recognizeFailed,
          title: l10n.errorRecognitionFailed,
          actionLabel: l10n.solveRetake,
          onAction: _retake,
        ),
      );
    }

    final problems = flow.recognized;
    final recognized = problems.isNotEmpty;
    final selected = recognized ? _selected.clamp(0, problems.length - 1) : 0;
    final names = [
      for (var i = 0; i < problems.length; i++) _name(l10n, problems[i], i),
    ];

    // 各题讲到哪了。看着每一道讲过的题的会话，它们的回复才不会因为没人看而被停掉
    final progress = <int, _Progress>{
      for (final entry in _sessionIds.entries)
        entry.key: ref.watch(
          tutorControllerProvider(entry.value).select(_progressOf),
        ),
    };
    final activeId = recognized ? _sessionIds[selected] : null;

    final activeOpen = (progress[selected] ?? _Progress.open) == _Progress.open;

    final wide = context.windowSize.atLeastExpanded;
    final imageCollapsed =
        _imageCollapsedByStudent ?? context.windowSize.isCompact;
    final height = MediaQuery.sizeOf(context).height;

    Widget page(double maxHeight) => _PageImage(
      bytes: bytes,
      size: size,
      problems: problems,
      names: names,
      selected: recognized ? selected : null,
      onSelect: (index) => _select(index, via: 'frame'),
      collapsible: !wide,
      collapsed: imageCollapsed,
      maxHeight: maxHeight,
      onToggle: () =>
          setState(() => _imageCollapsedByStudent = !imageCollapsed),
    );

    final banner = flow.poorQuality;
    final qualityBanner = banner == null
        ? null
        : AppCallout.banner(
            tone: AppTone.hint,
            icon: AppIcons.camera,
            message: banner.isBlurry
                ? l10n.solveQualityBlurry
                : l10n.solveQualityLighting,
            actionLabel: l10n.solveRetake,
            onAction: _retake,
          );

    Widget footerFor(int index, {bool completionOnly = false}) {
      final next = _nextOpen(index, problems.length, progress);
      return _FooterPane(
        key: ValueKey('footer-$index-${_sessionIds[index]}'),
        sessionId: _sessionIds[index]!,
        completionOnly: completionOnly,
        textController: _scratches[index]?.draft,
        streamStatus: next == null ? flow.streamStatus : null,
        count: problems.length,
        retryingPage: flow.retryingPage,
        onRetryPage: _retryPage,
        nextLabel: next == null ? null : l10n.solveNextQuestion,
        nextIcon: next == null ? AppIcons.camera : AppIcons.arrowForward,
        onNext: next == null
            ? () => context.go(AppRoutes.capture)
            : () => _select(next, via: 'next'),
        onHome: () => context.go(AppRoutes.home),
        onRestart: () => _restart(index),
        onSend: () {
          if (_scratchOpen) setState(() => _scratchOpen = false);
        },
      );
    }

    // 讲题区：识别出来之前是进度 / 失败说明，之后是每道题各自的对话和输入区
    final Widget talk;
    final Widget footer;
    if (recognized) {
      final visited = {..._sessionIds.keys, selected}.toList()..sort();
      talk = _PaneStack(
        selected: selected,
        indices: visited,
        fit: StackFit.expand,
        builder: (index) => _DialoguePane(
          key: ValueKey('talk-$index-${_sessionIds[index]}'),
          sessionId: _sessionIds[index],
          active: index == selected,
          recognized: problems[index],
          saved: _saved.contains(index),
          bottomPadding: wide ? AppSpacing.xxl : AppSizes.fabClearance,
          onEdit: () => _edit(index),
          onSave: () => _saveMistake(index),
          scratchOpen: index == selected && _scratchOpen,
          onOpenScratchpad: _scratches.containsKey(index)
              ? () => setState(() => _scratchOpen = true)
              : null,
          onReply: () {
            if (ref.read(captureFlowProvider).resultEpoch != flow.resultEpoch) {
              return;
            }
            _replied.add(index);
            _prefetchReady();
          },
        ),
      );
      footer = _PaneStack(
        selected: selected,
        indices: _sessionIds.keys.toList()..sort(),
        fit: StackFit.loose,
        builder: footerFor,
      );
    } else {
      talk = _StatePanel(
        flow: flow,
        onRetry: _retryRecognition,
        onRetake: _retake,
      );
      footer = const SizedBox.shrink();
    }

    Widget scratchpad({required Widget child}) => ScratchpadLayer(
      controller: recognized ? _scratches[selected]?.controller : null,
      open: _scratchOpen,
      onOpenChanged: (open) => setState(() => _scratchOpen = open),
      // 内容区自己的页边距
      margin: EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l +
            (progress[selected] == _Progress.done && !_scratchOpen
                ? AppSizes.minTouchTarget + AppSpacing.s
                : 0),
      ),
      // 识别出来的字放进这道题自己的输入框；这道题讲完 / 结束了就没有输入框
      onRead: recognized && activeId != null && activeOpen
          ? (reading) {
              final scratch = _scratches[selected];
              if (scratch == null) return;
              readIntoInput(context, scratch.draft, reading);
            }
          : null,
      child: child,
    );

    final inputPanel = ClipRSuperellipse(
      borderRadius: AppRadii.card,
      child: footer,
    );
    final Widget body;
    if (wide) {
      // 照片使用左栏完整高度，输入与提示固定在右栏底部。
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (flow.streamStatus == CaptureStreamStatus.interrupted)
            Semantics(
              liveRegion: true,
              child: AppCallout.banner(
                tone: AppTone.hint,
                message: flow.retryingPage
                    ? l10n.solveRetryingPage
                    : _pageRetryFailed && flow.error != null
                    ? l10n.errorMessage(flow.error!)
                    : l10n.solveReadInterrupted(problems.length),
                actionLabel: flow.retryingPage ? null : l10n.solveRetryPage,
                onAction: flow.retryingPage ? null : _retryPage,
              ),
            ),
          if (flow.pageImageStatus == CapturePageImageStatus.failed)
            AppCallout.banner(
              tone: AppTone.hint,
              message: l10n.solvePageImageUnavailable,
              actionLabel: l10n.commonRetry,
              onAction: () =>
                  ref.read(captureFlowProvider.notifier).retryPageImage(),
            ),
          ?qualityBanner,
          Expanded(
            child: scratchpad(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.l),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 4,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSizes.fabClearance,
                        ),
                        child: page(0),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.l),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: talk),
                          inputPanel,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (flow.streamStatus == CaptureStreamStatus.interrupted)
            Semantics(
              liveRegion: true,
              child: AppCallout.banner(
                tone: AppTone.hint,
                message: flow.retryingPage
                    ? l10n.solveRetryingPage
                    : _pageRetryFailed && flow.error != null
                    ? l10n.errorMessage(flow.error!)
                    : l10n.solveReadInterrupted(problems.length),
                actionLabel: flow.retryingPage ? null : l10n.solveRetryPage,
                onAction: flow.retryingPage ? null : _retryPage,
              ),
            ),
          if (flow.pageImageStatus == CapturePageImageStatus.failed)
            AppCallout.banner(
              tone: AppTone.hint,
              message: l10n.solvePageImageUnavailable,
              actionLabel: l10n.commonRetry,
              onAction: () =>
                  ref.read(captureFlowProvider.notifier).retryPageImage(),
            ),
          ?qualityBanner,
          Expanded(
            child: scratchpad(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.l),
                child: LayoutBuilder(
                  builder: (context, constraints) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      page(
                        math.max(
                          _pageMinHeight,
                          math.min(
                            height * _portraitImageShare,
                            constraints.maxHeight -
                                _pageHeaderHeight -
                                _talkMinHeight,
                          ),
                        ),
                      ),
                      Expanded(child: talk),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.l,
              right: AppSpacing.l,
              bottom: AppSpacing.l,
            ),
            child: inputPanel,
          ),
        ],
      );
    }

    final questionTabs = recognized
        ? AppQuestionTabs(
            key: ValueKey(flow.resultEpoch),
            tabs: [
              for (var i = 0; i < problems.length; i++)
                QuestionTab(
                  label: problems[i].label ?? '${i + 1}',
                  selectedLabel: names[i],
                  semanticsLabel: progress[i] == _Progress.done
                      ? l10n.solveTabDone(names[i])
                      : names[i],
                  done: progress[i] == _Progress.done,
                ),
            ],
            selected: selected,
            onSelected: (index) => _select(index, via: 'tab'),
          )
        : null;

    final Widget? questionHeader;
    if (questionTabs == null) {
      questionHeader = null;
    } else if (flow.streamStatus != CaptureStreamStatus.reading) {
      questionHeader = questionTabs;
    } else if (context.windowSize.isCompact) {
      questionHeader = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          questionTabs,
          const SizedBox(height: AppSpacing.xs),
          _ReadingNote(count: problems.length),
        ],
      );
    } else {
      questionHeader = Row(
        children: [
          Expanded(child: questionTabs),
          const SizedBox(width: AppSpacing.s),
          Flexible(
            child: _ReadingNote(count: problems.length, singleLine: true),
          ),
        ],
      );
    }

    final responsePage = TutorResponseOverlay(
      sessionId: activeId,
      held: _scratchOpen,
      onSend: () {
        if (_scratchOpen) setState(() => _scratchOpen = false);
      },
      child: AppStudyLayout(
        // 顶栏的标题位置是题号条：识别出几道题就有几个胶囊
        background: const ThinkingBackground(),
        title: context.windowSize.isCompact ? null : questionHeader,
        bottom: context.windowSize.isCompact ? questionHeader : null,
        leading: back,
        actions: [
          if (flow.canRetake)
            if (context.windowSize.isCompact)
              AppIconButton(
                onPressed: _retake,
                icon: AppIcons.camera,
                tooltip: l10n.solveRetake,
              )
            else
              AppButton.text(
                onPressed: _retake,
                icon: AppIcons.camera,
                label: l10n.solveRetake,
              ),
          if (flow.mode == CaptureMode.page &&
              recognized &&
              flow.streamStatus != CaptureStreamStatus.reading &&
              flow.streamStatus != CaptureStreamStatus.interrupted)
            if (context.windowSize.isCompact)
              AppIconButton(
                onPressed: _recrop,
                icon: AppIcons.crop,
                tooltip: l10n.solveRecropSingle,
              )
            else
              AppButton.text(
                onPressed: _recrop,
                icon: AppIcons.crop,
                label: l10n.solveRecropSingle,
              ),
          if (activeId != null && activeOpen)
            if (context.windowSize.isCompact)
              AppIconButton(
                onPressed: () => _confirmEnd(activeId),
                icon: AppIcons.close,
                tooltip: l10n.tutorEnd,
              )
            else
              AppButton.text(
                onPressed: () => _confirmEnd(activeId),
                label: l10n.tutorEnd,
              ),
        ],
        body: body,
      ),
    );
    return TutorCompletionOverlay(
      sessionId: activeId,
      held: _scratchOpen,
      completion: activeId == null
          ? const SizedBox.shrink()
          : footerFor(selected, completionOnly: true),
      child: responsePage,
    );
  }
}

/// 左边的整页：图片 + 每道题的框；重拍和重新框选在页面顶栏。
/// 竖屏 / 窄窗里可以收起，只留这一行。
class _PageImage extends StatelessWidget {
  const _PageImage({
    required this.bytes,
    required this.size,
    required this.problems,
    required this.names,
    required this.selected,
    required this.onSelect,
    required this.collapsible,
    required this.collapsed,
    required this.maxHeight,
    required this.onToggle,
  });

  final Uint8List bytes;
  final Size size;
  final List<RecognizedProblem> problems;
  final List<String> names;
  final int? selected;
  final ValueChanged<int> onSelect;
  final bool collapsible;
  final bool collapsed;
  final double maxHeight;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = PageRegionsView(
      bytes: bytes,
      size: size,
      problems: problems,
      names: names,
      selected: selected,
      onSelect: onSelect,
      semanticLabel: l10n.solvePageImage,
    );

    final header = Row(
      children: [
        if (collapsible)
          AppButton.text(
            onPressed: onToggle,
            size: AppButtonSize.small,
            icon: collapsed ? AppIcons.expandMore : AppIcons.expandLess,
            label: collapsed ? l10n.solveShowPage : l10n.solveHidePage,
          ),
      ],
    );

    if (collapsible) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          if (!collapsed) SizedBox(height: maxHeight, child: view),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Expanded(child: view)],
    );
  }
}

/// 一组「选中哪个就显示哪个」的面板：没选中的留在树里（不画、不响应、动画停掉、焦点收走），
/// 对话的滚动位置、输入框里没发出去的字、AI 正在进行的回复都不会因为切走而丢。
class _PaneStack extends StatelessWidget {
  const _PaneStack({
    required this.selected,
    required this.indices,
    required this.fit,
    required this.builder,
  });

  final int selected;
  final List<int> indices;
  final StackFit fit;
  final Widget Function(int index) builder;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: fit,
      children: [
        for (final index in indices)
          Offstage(
            key: ValueKey(index),
            offstage: index != selected,
            child: TickerMode(
              enabled: index == selected,
              child: ExcludeFocus(
                excluding: index != selected,
                child: builder(index),
              ),
            ),
          ),
      ],
    );
  }
}

/// 一道题的对话区：上面是讲题的步骤条，下面是对话，第一条是识别结果卡。
class _DialoguePane extends ConsumerWidget {
  const _DialoguePane({
    super.key,
    required this.sessionId,
    required this.active,
    required this.recognized,
    required this.saved,
    required this.bottomPadding,
    required this.onEdit,
    required this.onSave,
    required this.onReply,
    required this.scratchOpen,
    required this.onOpenScratchpad,
  });

  /// 会话还没建好（刚选中）时为空：只有识别结果卡。
  final String? sessionId;

  /// 是不是当前选中的题：只有它的作答反馈、提示、讲完才出声。
  final bool active;
  final RecognizedProblem recognized;
  final bool saved;
  final double bottomPadding;
  final VoidCallback onEdit;
  final VoidCallback onSave;

  /// 这道题的第一条 AI 内容到了。
  final VoidCallback onReply;
  final bool scratchOpen;
  final VoidCallback? onOpenScratchpad;

  static bool _hasReply(TutorViewState? vm) => vm?.session?.hasReply ?? false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = sessionId;
    var phase = TutorPhase.understand;
    TutorProgress? progress;
    var autoSaved = false;
    TutorViewState? vm;
    if (id != null) {
      final provider = tutorControllerProvider(id);
      vm = ref.watch(provider);
      ref.listen(provider, (previous, next) {
        if (active) reactToTutorChange(context, previous, next);
        if (!_hasReply(previous) && _hasReply(next)) onReply();
      });
      phase = ref.watch(
        provider.select((vm) => vm.session?.phase ?? TutorPhase.understand),
      );
      progress = ref.watch(provider.select((vm) => vm.session?.progress));
      // 讲完时因为用了提示、答错而自动入了错题本：卡片上也显示已存入
      autoSaved = ref.watch(
        provider.select((vm) => vm.recordedMistake == true),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.l,
            AppSpacing.m,
            AppSpacing.l,
            0,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: TutorPhaseBar(phase: phase, progress: progress),
          ),
        ),
        Expanded(
          child: TutorDialogueList(
            sessionId: id,
            trailing:
                !scratchOpen &&
                    !_hasReply(vm) &&
                    vm?.error == null &&
                    !(vm?.session?.abandoned ?? false) &&
                    vm?.session?.outcome == null &&
                    !(vm?.session?.turns.lastOrNull?.interrupted ?? false)
                ? _ThinkInvitation(onOpen: onOpenScratchpad)
                : null,
            bottomPadding: bottomPadding,
            header: RecognitionCard(
              recognized: recognized,
              sessionId: id,
              explainEnabled:
                  id != null &&
                  vm?.session != null &&
                  !(vm?.responding ?? true),
              saved: saved || autoSaved,
              onEdit: onEdit,
              onSave: onSave,
            ),
          ),
        ),
      ],
    );
  }
}

/// 一道题对话区底下的提示条和输入区（讲完了是结束卡，学生结束了是"已结束 + 重新讲"）。
class _FooterPane extends StatelessWidget {
  const _FooterPane({
    super.key,
    required this.sessionId,
    required this.textController,
    required this.nextLabel,
    required this.streamStatus,
    required this.count,
    required this.retryingPage,
    required this.onRetryPage,
    required this.nextIcon,
    required this.onNext,
    required this.onHome,
    required this.onRestart,
    required this.onSend,
    this.completionOnly = false,
  });

  final String sessionId;
  final bool completionOnly;
  final TextEditingController? textController;
  final String? nextLabel;
  final CaptureStreamStatus? streamStatus;
  final int count;
  final bool retryingPage;
  final VoidCallback onRetryPage;
  final IconData nextIcon;
  final VoidCallback onNext;
  final VoidCallback onHome;
  final VoidCallback onRestart;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return TutorFooter(
      sessionId: sessionId,
      completionOnly: completionOnly,
      textController: textController,
      compactInput: true,
      onHome: onHome,
      onNextProblem: onNext,
      nextLabel: nextLabel,
      pendingNote: streamStatus == CaptureStreamStatus.reading
          ? _ReadingNote(count: count)
          : streamStatus == CaptureStreamStatus.interrupted
          ? Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    retryingPage
                        ? context.l10n.solveRetryingPage
                        : context.l10n.solveReadInterrupted(count),
                  ),
                  if (!retryingPage)
                    AppButton.text(
                      label: context.l10n.solveRetryPage,
                      onPressed: onRetryPage,
                    ),
                ],
              ),
            )
          : null,
      nextIcon: nextIcon,
      endedPanel: _EndedPanel(onRestart: onRestart),
      onSend: onSend,
    );
  }
}

class _ReadingNote extends StatelessWidget {
  const _ReadingNote({required this.count, this.singleLine = false});
  final int count;
  final bool singleLine;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      context.l10n.solveReadingMore(count),
      maxLines: singleLine ? 1 : null,
      overflow: singleLine ? TextOverflow.ellipsis : null,
      style: context.textStyles.labelMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );
}

class _ThinkInvitation extends StatelessWidget {
  const _ThinkInvitation({required this.onOpen});
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        context.l10n.solveThinkWhilePreparing,
        style: context.textStyles.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (onOpen != null) ...[
        const SizedBox(height: AppSpacing.s),
        Semantics(
          container: true,
          button: true,
          label: context.l10n.solveOpenScratchpadSemantics,
          onTap: onOpen,
          excludeSemantics: true,
          child: AppButton.text(
            label: context.l10n.solveOpenScratchpad,
            icon: AppIcons.edit,
            onPressed: onOpen,
          ),
        ),
      ],
    ],
  );
}

class _EndedPanel extends StatelessWidget {
  const _EndedPanel({required this.onRestart});

  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppBottomPanel(
      child: Row(
        children: [
          Expanded(
            child: Text(l10n.solveEnded, style: context.textStyles.titleMedium),
          ),
          const SizedBox(width: AppSpacing.m),
          AppButton.primary(
            onPressed: onRestart,
            size: AppButtonSize.medium,
            icon: AppIcons.retry,
            label: l10n.solveRestart,
          ),
        ],
      ),
    );
  }
}

/// 识别出来之前右边显示的东西：正在识别，或者识别失败（重试 / 重拍）。
class _StatePanel extends StatelessWidget {
  const _StatePanel({
    required this.flow,
    required this.onRetry,
    required this.onRetake,
  });

  final CaptureFlowState flow;
  final VoidCallback onRetry;
  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (flow.stage != CaptureStage.failed) {
      return _RecognizingView(page: flow.mode == CaptureMode.page);
    }
    final error = flow.error ?? const RecognitionFailedException('unknown');
    // 照片还在、错误是网络之类能再试的：重试不用重新拍。认不出题目这类，重试也一样，只能重拍
    final canRetry = error.retryable && flow.processed != null;
    final canRetake = flow.canRetake;
    return EmptyView(
      icon: error is RecognitionFailedException
          ? AppIcons.recognizeFailed
          : AppIcons.cloudOff,
      tone: AppTone.hint,
      title: l10n.errorMessage(error),
      actionLabel: canRetry
          ? l10n.commonRetry
          : (canRetake ? l10n.solveRetake : null),
      onAction: canRetry ? onRetry : (canRetake ? onRetake : null),
      secondaryLabel: canRetry && canRetake ? l10n.solveRetake : null,
      onSecondary: canRetry && canRetake ? onRetake : null,
    );
  }
}

/// "正在识别…"：一本翻页的书；超过 3 秒书页散开成扇形，换成"题目有点长，马上就好…"
/// （等待超过 3 秒要给具体的话）。
class _RecognizingView extends StatefulWidget {
  const _RecognizingView({required this.page});

  final bool page;

  @override
  State<_RecognizingView> createState() => _RecognizingViewState();
}

class _RecognizingViewState extends State<_RecognizingView> {
  static const _slowAfter = Duration(seconds: 3);

  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_slowAfter, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ThinkingView(
      deep: _slow,
      message: _slow
          ? l10n.captureRecognizingSlow
          : (widget.page
                ? l10n.captureRecognizingPage
                : l10n.captureRecognizing),
    );
  }
}
