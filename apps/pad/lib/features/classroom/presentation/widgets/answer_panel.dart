import 'dart:async';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';
import '../../../../shared/ink/ink_canvas.dart';
import '../../../../shared/ink/ink_controller.dart';
import '../../../../shared/ink/ink_models.dart';
import '../../../../shared/widgets/answer_area.dart';
import '../../../../shared/widgets/problem_view.dart';
import '../../../../shared/widgets/question_workspace.dart';
import '../../domain/classroom_outcome.dart';
import '../classroom_controller.dart';
import 'every_second.dart';

class ClassroomAnswering extends ConsumerStatefulWidget {
  const ClassroomAnswering({
    super.key,
    required this.items,
    required this.offline,
  });

  final List<cp.OpenItem> items;

  final bool offline;

  @override
  ConsumerState<ClassroomAnswering> createState() => _ClassroomAnsweringState();
}

class _ClassroomAnsweringState extends ConsumerState<ClassroomAnswering> {
  String? _selectedId;
  final Map<String, cp.Answer> _drafts = {};
  final Map<String, TextEditingController> _texts = {};
  final Map<String, Future<Problem>> _problems = {};
  String? _uploading;
  final Map<String, FocusNode> _focus = {};
  final Map<String, InkController> _scratch = {};
  final Set<String> _scratchOpen = {};
  Timer? _workTimer;
  ({String view, String item, int inkRevision, cp.Answer? draft})? _sentWork;

  ClassroomController get _controller =>
      ref.read(classroomControllerProvider.notifier);

  cp.OpenItem get _current => widget.items.firstWhere(
    (open) => open.opened.item.itemId == _selectedId,
    orElse: () => widget.items.first,
  );

  @override
  void dispose() {
    _workTimer?.cancel();
    for (final text in _texts.values) {
      text.dispose();
    }
    for (final focus in _focus.values) {
      focus.dispose();
    }
    for (final ink in _scratch.values) {
      ink.dispose();
    }
    super.dispose();
  }

  InkController _inkFor(String itemId) => _scratch.putIfAbsent(
    itemId,
    () => InkController()..onCommitted = _queueWork,
  );

  void _queueWork() {
    if (widget.offline || _controller.session?.viewId == null) {
      _workTimer?.cancel();
      _workTimer = null;
      _sentWork = null;
      return;
    }
    _workTimer ??= Timer(const Duration(milliseconds: 180), () {
      _workTimer = null;
      if (!mounted || widget.offline) return;
      final viewId = _controller.session?.viewId;
      if (viewId == null) return;
      final open = _current;
      final item = open.opened.item.itemId;
      final ink = _inkFor(item);
      final draft = _drafts[item] ?? open.mine?.answer;
      final snapshot = (
        view: viewId,
        item: item,
        inkRevision: ink.revision,
        draft: draft,
      );
      if (_sentWork == snapshot) return;
      if (_controller.sendWork(
        itemId: item,
        draft: draft,
        ink: _viewInk(ink.strokes),
      )) {
        _sentWork = snapshot;
      }
    });
  }

  List<cp.InkOp> _viewInk(List<InkStroke> strokes) {
    final recent = <cp.InkOp>[];
    var remaining = 20000;
    for (final stroke in strokes.reversed.take(199)) {
      if (remaining == 0) break;
      if (stroke.points.isEmpty) continue;
      final count = stroke.points.length.clamp(1, remaining.clamp(1, 2000));
      final step = count == 1 ? 0 : (stroke.points.length - 1) / (count - 1);
      recent.add(
        cp.InkOpAdd(
          strokeId: stroke.id,
          color: InkPalette.recognition.resolve(stroke.color).toARGB32(),
          width: stroke.width,
          points: [
            for (var i = 0; i < count; i++)
              ..._wirePoint(stroke.points[(i * step).round()]),
          ],
        ),
      );
      remaining -= count;
    }
    return [const cp.InkOpClear(), ...recent.reversed];
  }

  List<double> _wirePoint(InkPoint point) => [
    (point.x * 10).round() / 10,
    (point.y * 10).round() / 10,
    (point.pressure * 10).round() / 10,
  ];

  TextEditingController _textFor(String itemId, String? initial) =>
      _texts.putIfAbsent(itemId, () => TextEditingController(text: initial));

  void _submit(cp.OpenItem open) {
    final itemId = open.opened.item.itemId;
    final answer = _drafts[itemId];
    if (answer == null) return;
    _controller.submit(
      itemId,
      answer,
      elapsedMs: _controller.nowMs - open.receivedAtMs,
    );
  }

  Future<void> _photo(cp.OpenItem open) async {
    final itemId = open.opened.item.itemId;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2048,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => _uploading = itemId);
    final bytes = await picked.readAsBytes();
    await _controller.submitPhoto(
      itemId,
      bytes,
      elapsedMs: _controller.nowMs - open.receivedAtMs,
    );
    if (mounted) setState(() => _uploading = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = widget.items;
    final open = _current;
    final item = open.opened.item;
    final itemId = item.itemId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.shown(itemId);
      _queueWork();
    });
    final index = items.indexOf(open);
    final mine = open.mine;
    final changeable = mine == null || open.opened.allowChange;
    final done = items.where((o) => o.mine?.accepted ?? false).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (items.length > 1) ...[
          AppQuestionTabs(
            tabs: [
              for (final (i, o) in items.indexed)
                QuestionTab(
                  label: '${o.opened.item.printedNumber ?? i + 1}',
                  selectedLabel: l10n.classroomItemN(
                    o.opened.item.printedNumber ?? i + 1,
                  ),
                  semanticsLabel: l10n.classroomItemN(
                    o.opened.item.printedNumber ?? i + 1,
                  ),
                  done: o.mine?.accepted ?? false,
                ),
            ],
            selected: index,
            onSelected: (i) =>
                setState(() => _selectedId = items[i].opened.item.itemId),
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            l10n.classroomSetProgress(done, items.length),
            style: context.textStyles.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.l),
        ],
        if (items.length == 1 && item.printedNumber != null)
          Text(
            l10n.classroomItemN(item.printedNumber!),
            style: context.textStyles.titleMedium,
          ),
        if (open.remainingMs(_controller.nowMs) != null)
          EverySecond(
            builder: (_) => Text(
              l10n.classroomTimeLeft(
                _clock(open.remainingMs(_controller.nowMs) ?? 0),
              ),
              style: context.textStyles.titleMedium,
            ),
          ),
        Expanded(
          child: QuestionWorkspace(
            scrollKey: itemId,
            scrollPrefix: 'classroom',
            scratch: _inkFor(itemId),
            scratchOpen: _scratchOpen.contains(itemId),
            onScratchOpenChanged: (value) => setState(() {
              if (value) {
                _scratchOpen.add(itemId);
              } else {
                _scratchOpen.remove(itemId);
              }
            }),
            question: Padding(
              padding: const EdgeInsets.all(AppSpacing.l),
              child: FutureBuilder<Problem>(
                future: _problems.putIfAbsent(
                  itemId,
                  () => _controller.problemOf(item),
                ),
                builder: (context, snapshot) => ProblemView(
                  problem: snapshot.data ?? problemFromItem(item),
                  showImage: true,
                  showOptions: false,
                  style: item.problem.stem.length < 160
                      ? context.textStyles.titleLarge?.copyWith(height: 1.6)
                      : context.textStyles.bodyLarge,
                ),
              ),
            ),
            answer: _input(open, enabled: changeable && _uploading != itemId),
            actions: AppCard(
              child: Wrap(
                spacing: AppSpacing.m,
                runSpacing: AppSpacing.s,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_status(open) case final status?)
                    Text(status, style: context.textStyles.bodyMedium),
                  if (item.kind != cp.ItemKind.subjective)
                    AppButton.primary(
                      label: mine == null
                          ? l10n.classroomSubmit
                          : l10n.classroomResubmit,
                      onPressed:
                          changeable &&
                              _drafts[itemId] != null &&
                              _drafts[itemId] != mine?.answer
                          ? () => _submit(open)
                          : null,
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String? _status(cp.OpenItem open) {
    final l10n = context.l10n;
    final mine = open.mine;
    if (_uploading == open.opened.item.itemId) {
      return l10n.classroomPhotoUploading;
    }
    if (mine == null) return null;
    if (mine.status == null) {
      return widget.offline
          ? l10n.classroomOfflineSaved
          : l10n.classroomSubmitting;
    }
    return mine.accepted ? l10n.classroomSubmitted : null;
  }

  Widget _input(cp.OpenItem open, {required bool enabled}) {
    final l10n = context.l10n;
    final item = open.opened.item;
    final itemId = item.itemId;
    final draft = _drafts[itemId] ?? open.mine?.answer;
    void set(cp.Answer answer) => setState(() => _drafts[itemId] = answer);
    switch (item.kind) {
      case cp.ItemKind.choice:
        final chosen = draft is cp.AnswerChoice ? draft.option : null;
        return ChoiceAnswerArea(
          problem: problemFromItem(item),
          selected: chosen,
          onSelect: (key) => set(cp.AnswerChoice(option: key)),
          locked: !enabled,
        );
      case cp.ItemKind.multiChoice:
        final chosen = draft is cp.AnswerMultiChoice
            ? draft.options
            : const <String>[];
        return _Options(
          options: item.problem.options,
          isSelected: chosen.contains,
          onTap: enabled
              ? (key) {
                  final next = chosen.contains(key)
                      ? chosen.where((k) => k != key).toList()
                      : [...chosen, key];
                  if (next.isEmpty) {
                    setState(() => _drafts.remove(itemId));
                  } else {
                    set(cp.AnswerMultiChoice(options: next..sort()));
                  }
                }
              : null,
        );
      case cp.ItemKind.trueFalse:
        final value = draft is cp.AnswerTrueFalse ? draft.value : null;
        return _Options(
          options: [
            cp.ProblemOption(key: 't', text: l10n.classroomTrue),
            cp.ProblemOption(key: 'f', text: l10n.classroomFalse),
          ],
          letters: const {'t': '✓', 'f': '✗'},
          isSelected: (key) => value != null && (key == 't') == value,
          onTap: enabled
              ? (key) => set(cp.AnswerTrueFalse(value: key == 't'))
              : null,
        );
      case cp.ItemKind.number || cp.ItemKind.expression:
        final number = item.kind == cp.ItemKind.number;
        final text = _textFor(itemId, switch (open.mine?.answer) {
          cp.AnswerNumber(:final text) ||
          cp.AnswerExpression(:final text) => text,
          _ => null,
        });
        return TextAnswerArea(
          controller: text,
          focusNode: _focus.putIfAbsent(itemId, FocusNode.new),
          locked: !enabled,
          keyboardType: number
              ? const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                )
              : TextInputType.text,
          onChanged: (value) {
            final trimmed = value.trim();
            if (trimmed.isEmpty) {
              setState(() => _drafts.remove(itemId));
            } else {
              set(
                number
                    ? cp.AnswerNumber(text: trimmed)
                    : cp.AnswerExpression(text: trimmed),
              );
            }
          },
          onSubmit: () {
            if (enabled) _submit(open);
          },
        );
      case cp.ItemKind.subjective:
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton.primary(
            icon: AppIcons.camera,
            label: open.mine == null
                ? l10n.classroomPhotoAction
                : l10n.classroomResubmit,
            loading: _uploading == itemId,
            onPressed: enabled ? () => unawaited(_photo(open)) : null,
          ),
        );
    }
  }

  static String _clock(int ms) {
    final seconds = (ms / 1000).ceil();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}

class _Options extends StatelessWidget {
  const _Options({
    required this.options,
    required this.isSelected,
    required this.onTap,
    this.letters = const {},
  });

  final List<cp.ProblemOption> options;
  final bool Function(String key) isSelected;
  final ValueChanged<String>? onTap;
  final Map<String, String> letters;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onTap = this.onTap;
    return Wrap(
      spacing: AppSpacing.m,
      runSpacing: AppSpacing.m,
      children: [
        for (final option in options)
          ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: AppSizes.optionTileMinWidth,
              maxWidth: option.text.isEmpty
                  ? AppSizes.optionTileMinWidth
                  : AppSizes.practiceAnswerWidth,
            ),
            child: AppOptionTile(
              roomy: true,
              letter: letters[option.key] ?? option.key.toUpperCase(),
              content: MathText(option.text),
              visual: isSelected(option.key)
                  ? OptionVisual.selected
                  : OptionVisual.idle,
              onTap: onTap == null ? null : () => onTap(option.key),
              semanticsLabel: letters.containsKey(option.key)
                  ? option.text
                  : option.text.isEmpty
                  ? l10n.classroomOptionLabel(option.key.toUpperCase())
                  : '${option.key.toUpperCase()}，${option.text.replaceAll(r'$', '')}',
            ),
          ),
      ],
    );
  }
}
