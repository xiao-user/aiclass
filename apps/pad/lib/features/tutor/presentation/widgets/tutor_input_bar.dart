import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem_text.dart';
import '../../domain/tutor_protocol.dart';

typedef SendInput = void Function(StudentInput input, String displayText);

/// 讲题输入区：AI 在等什么，这里就变成什么（选项 / 数字 / 文字）；
/// 常驻「给我提示」与快捷回复。
class TutorInputBar extends StatefulWidget {
  const TutorInputBar({
    super.key,
    required this.awaiting,
    required this.hint,
    required this.responding,
    required this.onSend,
    this.onOpenScratchpad,
  });

  final AwaitingInput awaiting;
  final HintState hint;
  final bool responding;
  final SendInput onSend;

  /// 竖屏 / 窄窗下草稿纸不常驻，从这里打开。
  final VoidCallback? onOpenScratchpad;

  @override
  State<TutorInputBar> createState() => _TutorInputBarState();
}

class _TutorInputBarState extends State<TutorInputBar> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  static const _mathKeys = ['/', '√', '²', 'π', '(', ')', '−', 'x'];

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _numeric => widget.awaiting.kind == AwaitingKind.number;

  void _submitText() {
    final raw = _text.text.trim();
    if (raw.isEmpty) return;
    final looksNumeric = RegExp(r'^[-−+]?[\d.,/\s]+[^\d]{0,3}$').hasMatch(raw);
    final unit = widget.awaiting.unit;
    final input = _numeric && looksNumeric
        ? StudentInput.number(value: raw)
        : StudentInput.text(text: raw);
    final display =
        _numeric && looksNumeric && unit != null && !raw.endsWith(unit)
        ? '$raw $unit'
        : raw;
    widget.onSend(input, display);
    _text.clear();
  }

  void _insert(String symbol) {
    final value = _text.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final text = value.text.replaceRange(
      selection.start,
      selection.end,
      symbol,
    );
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: selection.start + symbol.length,
      ),
    );
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final awaiting = widget.awaiting;
    final choices = awaiting.kind == AwaitingKind.choice
        ? awaiting.choices
        : const <InputChoice>[];

    return AppBottomPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (choices.isNotEmpty) ...[
            _ChoiceList(
              choices: choices,
              onChoose: (choice) => widget.onSend(
                StudentInput.choice(key: choice.key),
                '${choice.key.toUpperCase()}. ${choice.text}',
              ),
            ),
            const SizedBox(height: AppSpacing.m),
          ],
          if (awaiting.kind != AwaitingKind.choice)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: Wrap(
                spacing: AppSpacing.s,
                children: [
                  for (final key in _mathKeys)
                    AppChip(label: key, onPressed: () => _insert(key)),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  controller: _text,
                  focusNode: _focus,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submitText(),
                  keyboardType: _numeric
                      ? const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        )
                      : TextInputType.text,
                  hint:
                      awaiting.placeholder ??
                      (awaiting.kind == AwaitingKind.choice
                          ? l10n.tutorInputChoiceHint
                          : l10n.tutorInputHint),
                  // 单位离输入框的右边框留一格，不贴边
                  suffix: _numeric && awaiting.unit != null
                      ? Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.m,
                          ),
                          child: Text(awaiting.unit!),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              AppIconButton(
                tooltip: l10n.tutorSend,
                kind: AppIconButtonKind.filled,
                size: AppIconButtonSize.large,
                onPressed: _submitText,
                icon: AppIcons.arrowUp,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HintButton(
                hint: widget.hint,
                onPressed: () => widget.onSend(
                  StudentInput.hintRequest(level: widget.hint.nextLevel),
                  l10n.tutorAskHint(widget.hint.nextLevel),
                ),
              ),
              for (final (command, label) in [
                (TutorCommand.dontUnderstand, l10n.tutorQuickDontUnderstand),
                (TutorCommand.rephrase, l10n.tutorQuickRephrase),
                (TutorCommand.iSolvedIt, l10n.tutorQuickSolved),
              ])
                AppChip(
                  label: label,
                  onPressed: () => widget.onSend(
                    StudentInput.command(command: command),
                    label,
                  ),
                ),
              if (widget.onOpenScratchpad != null)
                AppChip(
                  icon: AppIcons.handwrite,
                  label: l10n.tutorScratchpad,
                  onPressed: widget.onOpenScratchpad,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 选项：和练习里一样的选项块（字母徽章 + 内容，有底边、按下去会下沉）。
/// 都很短（一个数、简单的式子）就排成一排等宽的块，放不下的换行；只要有一个长的
/// （整句话、长公式），就改成一行一个整行的块：文字能换行，不会冲出屏幕（真题的选项常常是一整句话）。
/// 选项很长、很多时，选项区最多占窗口高度的一部分，在里面滚动，留出对话区。
class _ChoiceList extends StatelessWidget {
  const _ChoiceList({required this.choices, required this.onChoose});

  final List<InputChoice> choices;
  final ValueChanged<InputChoice> onChoose;

  /// 选项的大致宽度（以一个汉字的宽度为 1）不超过这么多，才排成一排等宽的块。
  static const _compactWidth = 8.0;

  /// 整行选项块占窗口高度的比例上限。
  static const _maxHeightShare = 0.4;

  Widget _tile(InputChoice choice) => AppOptionTile(
    letter: choice.key.toUpperCase(),
    content: MathText(choice.text),
    visual: OptionVisual.idle,
    onTap: () => onChoose(choice),
    semanticsLabel:
        '${choice.key.toUpperCase()}，${choice.text.replaceAll(r'$', '')}',
  );

  @override
  Widget build(BuildContext context) {
    final compact = choices.every(
      (c) => estimateTextWidth(c.text) <= _compactWidth,
    );
    if (compact) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // 一排放几块：每块不窄于 optionTileMinWidth，块数不超过选项数
          final fit =
              (constraints.maxWidth + AppSpacing.s) ~/
              (AppSizes.optionTileMinWidth + AppSpacing.s);
          final columns = fit.clamp(1, choices.length);
          final width =
              (constraints.maxWidth - AppSpacing.s * (columns - 1)) / columns;
          return Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              for (final choice in choices)
                SizedBox(width: width, child: _tile(choice)),
            ],
          );
        },
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * _maxHeightShare,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final choice in choices) ...[
              _tile(choice),
              const SizedBox(height: AppSpacing.s),
            ],
          ],
        ),
      ),
    );
  }
}

class _HintButton extends StatelessWidget {
  const _HintButton({required this.hint, required this.onPressed});

  final HintState hint;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lockedText = switch (hint.lockedReason) {
      HintLockReason.tryFirst => l10n.tutorHintLockedTryFirst,
      HintLockReason.needAttempts => l10n.tutorHintLockedAttempts(
        hint.attemptsNeeded ?? 1,
      ),
      HintLockReason.maxReached => l10n.tutorHintLockedMax,
      null => null,
    };
    // 未解锁原因显示在按钮里的第二行，而不是按钮旁边：
    // 输入区高度保持不变，选项按钮不会在学生点击时突然移位
    return AppButton.tonal(
      tone: AppTone.hint,
      // 未解锁时也允许点击：网关会回复原因，学生能看到为什么还不能看
      onPressed: hint.exhausted ? null : onPressed,
      icon: AppIcons.hint,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.tutorHintButton(hint.nextLevel)),
          if (lockedText != null && !hint.available)
            Text(
              lockedText,
              style: context.textStyles.labelMedium?.copyWith(
                color: context.tone(AppTone.hint).onContainer,
              ),
            ),
        ],
      ),
    );
  }
}
