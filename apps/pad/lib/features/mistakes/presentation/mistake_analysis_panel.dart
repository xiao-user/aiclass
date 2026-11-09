part of 'mistake_detail_view.dart';

class _MistakeAnalysisPanel extends StatefulWidget {
  const _MistakeAnalysisPanel({
    super.key,
    required this.entry,
    required this.revealed,
    required this.imageBusy,
    required this.onClose,
    required this.onReveal,
    required this.onEdit,
    required this.onAddImage,
    required this.onRemoveImage,
    required this.onRedo,
  });
  final MistakeEntry entry;
  final bool revealed;
  final bool imageBusy;
  final VoidCallback onClose, onReveal, onEdit, onAddImage, onRedo;
  final ValueChanged<String> onRemoveImage;
  @override
  State<_MistakeAnalysisPanel> createState() => _MistakeAnalysisPanelState();
}

class _MistakeAnalysisPanelState extends State<_MistakeAnalysisPanel> {
  final _scroll = ScrollController();
  final _sections = List.generate(4, (_) => GlobalKey());
  final _viewport = GlobalKey();
  int _selected = 0;
  bool _jumping = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_jumping) return;
    final viewport = _viewport.currentContext?.findRenderObject() as RenderBox?;
    if (viewport == null || !viewport.hasSize) return;
    var selected = 0;
    for (var i = 0; i < _sections.length; i++) {
      final box = _sections[i].currentContext?.findRenderObject() as RenderBox?;
      if (box != null &&
          box.hasSize &&
          box.localToGlobal(Offset.zero, ancestor: viewport).dy <=
              AppSpacing.xl) {
        selected = i;
      }
    }
    if (_scroll.hasClients && _scroll.position.extentAfter < AppSpacing.s) {
      selected = 3;
    }
    if (_selected != selected) setState(() => _selected = selected);
  }

  Future<void> _jump(int index) async {
    final target = _sections[index].currentContext;
    if (target == null) return;
    setState(() => _selected = index);
    _jumping = true;
    try {
      await Scrollable.ensureVisible(
        target,
        duration: context.motion(AppMotion.normal),
        curve: AppMotion.standard,
      );
    } finally {
      _jumping = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final labels = [
      l10n.mistakesReferenceAnswer,
      l10n.mistakesResources,
      l10n.mistakesTextAnalysis,
      l10n.mistakesQuestionAnalysis,
    ];
    return Actions(
      actions: {
        DismissIntent: CallbackAction<DismissIntent>(
          onInvoke: (_) {
            widget.onClose();
            return null;
          },
        ),
      },
      child: AppMistakePanel(
        sheet: true,
        child: Column(
          children: [
            SizedBox(
              height: AppSizes.minTouchTarget,
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragEnd: (details) {
                        if ((details.primaryVelocity ?? 0) > 250) {
                          widget.onClose();
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.l),
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: context.colors.onSurface.withValues(
                              alpha: 0.08,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          child: const SizedBox(
                            width: AppSizes.tutorDockHandleWidth,
                            height: AppSizes.tutorDockHandleHeight,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: AppMistakeIconButton(
                      label: l10n.commonClose,
                      close: true,
                      onPressed: widget.onClose,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final verticalNav =
                      constraints.maxWidth >=
                      context.scaled(AppSizes.contentNarrow);
                  final nav = [
                    for (var i = 0; i < labels.length; i++)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: verticalNav ? AppSpacing.l : 0,
                          right: verticalNav ? 0 : AppSpacing.s,
                        ),
                        child: AppMistakeButton(
                          label: labels[i],
                          selected: _selected == i,
                          navigation: true,
                          onPressed: () => _jump(i),
                        ),
                      ),
                  ];
                  final content = SingleChildScrollView(
                    key: _viewport,
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xxl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.xl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _section(0, labels[0], child: _answer()),
                        _section(
                          1,
                          labels[1],
                          child: AppMistakeLessonBanner(
                            title: l10n.mistakesLessonTitle,
                            subtitle: l10n.mistakesLessonSubtitle,
                            action: ProblemExplainButton(
                              problem: widget.entry.problem,
                              builder: (context, onPressed) => AppMistakeButton(
                                label: l10n.mistakesStartExplanation,
                                onPressed: onPressed,
                                lesson: true,
                                iconAsset: 'imgIconArrowTriangleRight',
                              ),
                            ),
                          ),
                        ),
                        _section(
                          2,
                          labels[2],
                          actions: Wrap(
                            spacing: AppSpacing.s,
                            children: [
                              AppMistakeButton(
                                label: l10n.mistakesEdit,
                                quiet: true,
                                ghost: true,
                                iconAsset: 'imgIconWriting',
                                onPressed: widget.onEdit,
                              ),
                              AppMistakeButton(
                                label: l10n.mistakesAddImage,
                                quiet: true,
                                ghost: true,
                                iconAsset: 'imgIconCamera1',
                                onPressed: widget.imageBusy
                                    ? null
                                    : widget.onAddImage,
                              ),
                            ],
                          ),
                          child: _text(),
                        ),
                        _section(
                          3,
                          labels[3],
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _MasterySection(entry: widget.entry),
                              if (widget.revealed)
                                MistakeDraftCard(
                                  sessionId: widget.entry.sessionId,
                                ),
                              if (widget.entry.review.history.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xl),
                                Text(
                                  l10n.mistakesHistory,
                                  style: AppMistakeStyle.body(context),
                                ),
                                for (final record
                                    in widget.entry.review.history.reversed)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: AppSpacing.m,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            l10n.reviewOutcomeLabel(
                                              record.outcome,
                                            ),
                                            style: AppMistakeStyle.body(
                                              context,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          l10n.shortDate(record.at),
                                          style: AppMistakeStyle.label(context),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                  if (!verticalNav) {
                    return Column(
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.l,
                          ),
                          child: Row(children: nav),
                        ),
                        const SizedBox(height: AppSpacing.m),
                        Expanded(child: content),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: context.scaled(AppMistakeStyle.navWidth),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(left: AppSpacing.l),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: nav,
                          ),
                        ),
                      ),
                      // Figma 的目录分隔资产，保持原 SVG 根尺寸，以旋转方式竖排。
                      SizedBox(
                        width: AppSizes.borderThin,
                        child: ClipRect(
                          child: OverflowBox(
                            maxHeight: 714,
                            child: RotatedBox(
                              quarterTurns: 1,
                              child: Image.asset(
                                '${AppMistakeStyle.assetRoot}imgLine273.png',
                                width: 714,
                                height: AppSizes.borderThin,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: content),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(
    int index,
    String title, {
    required Widget child,
    Widget? actions,
  }) => Padding(
    key: _sections[index],
    padding: const EdgeInsets.only(bottom: AppSpacing.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (actions == null) return AppMistakeHeading(title: title);
            if (constraints.maxWidth <
                context.scaled(AppSizes.practiceAnswerWidth)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppMistakeHeading(title: title),
                  actions,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: AppMistakeHeading(title: title)),
                actions,
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.m),
        child,
      ],
    ),
  );

  Widget _answer() {
    final entry = widget.entry;
    if (entry.finalAnswer?.trim().isNotEmpty != true) {
      // 空态里直接给出路：重做讲完才会补上答案和方法（和「编辑」菜单里的是同一个动作）
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCallout(
            tone: AppTone.hint,
            message: context.l10n.mistakesNoAnswerYet,
          ),
          const SizedBox(height: AppSpacing.m),
          // 白底的解析面板上，默认的白色胶囊会隐形，这里是这一步唯一该点的按钮，用主色
          AppMistakeButton(
            label: context.l10n.mistakesRedo,
            primary: true,
            onPressed: widget.onRedo,
          ),
        ],
      );
    }
    if (!widget.revealed) {
      return AppMistakeAnswerCover(
        label: context.l10n.mistakesViewAnswer,
        onReveal: widget.onReveal,
      );
    }
    return AppMistakePanel(
      inset: true,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: MathText(
        entry.finalAnswer!,
        style: AppMistakeStyle.question(context),
      ),
    );
  }

  Widget _text() {
    final entry = widget.entry;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (entry.methodPoints.isEmpty)
          Text(
            context.l10n.mistakesNoMethod,
            style: AppMistakeStyle.label(context),
          ),
        for (final point in entry.methodPoints)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.l),
            child: MathText(point, style: AppMistakeStyle.reading(context)),
          ),
        if (entry.explanationNote?.trim().isNotEmpty == true) ...[
          Text(
            context.l10n.mistakesPersonalNote,
            style: AppMistakeStyle.label(context),
          ),
          const SizedBox(height: AppSpacing.s),
          MathText(
            entry.explanationNote!,
            style: AppMistakeStyle.reading(context),
          ),
        ],
        for (final path in entry.explanationImagePaths)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProblemImage(relativePath: path),
                AppMistakeButton(
                  label: context.l10n.mistakesRemoveImage,
                  quiet: true,
                  ghost: true,
                  onPressed: () => widget.onRemoveImage(path),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
