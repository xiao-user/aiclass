import 'package:flutter/material.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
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
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: [
                for (final choice in choices)
                  AppButton.outline(
                    onPressed: () => widget.onSend(
                      StudentInput.choice(key: choice.key),
                      '${choice.key.toUpperCase()}. ${choice.text}',
                    ),
                    child: MathText(
                      '${choice.key.toUpperCase()}. ${choice.text}',
                    ),
                  ),
              ],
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
                    ActionChip(
                      label: Text(key),
                      onPressed: () => _insert(key),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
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
                  decoration: InputDecoration(
                    hintText:
                        awaiting.placeholder ??
                        (awaiting.kind == AwaitingKind.choice
                            ? l10n.tutorInputChoiceHint
                            : l10n.tutorInputHint),
                    suffixText: _numeric ? awaiting.unit : null,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              AppIconButton(
                tooltip: l10n.tutorSend,
                kind: AppIconButtonKind.filled,
                size: AppIconButtonSize.large,
                onPressed: _submitText,
                icon: Icons.arrow_upward_rounded,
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
                ActionChip(
                  label: Text(label),
                  onPressed: () => widget.onSend(
                    StudentInput.command(command: command),
                    label,
                  ),
                ),
              if (widget.onOpenScratchpad != null)
                ActionChip(
                  avatar: const Icon(Icons.draw_outlined),
                  label: Text(l10n.tutorScratchpad),
                  onPressed: widget.onOpenScratchpad,
                ),
            ],
          ),
        ],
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
      icon: Icons.lightbulb_outline_rounded,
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
