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
    required this.onStop,
    this.compact = false,
    this.padding = const EdgeInsets.all(AppSpacing.l),
    this.maxHeight,
  });

  final AwaitingInput awaiting;
  final HintState hint;
  final bool responding;
  final SendInput onSend;
  final VoidCallback onStop;
  final bool compact;
  final EdgeInsetsGeometry padding;
  final double? maxHeight;

  @override
  State<TutorInputBar> createState() => _TutorInputBarState();
}

class _TutorInputBarState extends State<TutorInputBar> {
  final _text = TextEditingController();
  final _focus = FocusNode();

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final awaiting = widget.awaiting;
    final choices = awaiting.kind == AwaitingKind.choice
        ? awaiting.choices
        : const <InputChoice>[];
    // A workspace height cap must still leave room for the persistent controls
    // when the software keyboard reduces the available height.
    final composerHeight =
        context.scaled(AppSizes.buttonLarge + AppSizes.minTouchTarget) +
        AppSpacing.s +
        widget.padding.resolve(Directionality.of(context)).vertical;
    final workspaceHeight = widget.maxHeight?.clamp(
      composerHeight,
      double.infinity,
    );

    final quickActions = Wrap(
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
          AppTutorQuickAction(
            label: label,
            onPressed: () =>
                widget.onSend(StudentInput.command(command: command), label),
          ),
      ],
    );

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight:
              workspaceHeight ??
              (MediaQuery.sizeOf(context).height -
                      MediaQuery.viewInsetsOf(context).bottom) *
                  (context.windowSize.isCompact ? 0.55 : 0.75),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (choices.isNotEmpty)
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight:
                        (MediaQuery.sizeOf(context).height -
                            MediaQuery.viewInsetsOf(context).bottom) *
                        0.6,
                  ),
                  child: AppTutorResponsePanel(
                    child: _ChoiceList(
                      choices: choices,
                      onChoose: (choice) => widget.onSend(
                        StudentInput.choice(key: choice.key),
                        '${choice.key.toUpperCase()}. ${choice.text}',
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: widget.padding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: context.windowSize.isCompact
                        ? SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: quickActions,
                          )
                        : quickActions,
                  ),
                  const SizedBox(height: AppSpacing.s),
                  Row(
                    children: [
                      AppTutorComposerButton(
                        icon: AppIcons.keyboard,
                        tooltip: l10n.tutorKeyboard,
                        onPressed: _focus.requestFocus,
                      ),
                      const SizedBox(width: AppSpacing.m),
                      Expanded(
                        child: AppTutorSurface(
                          blackOverlay: true,
                          child: AppTextField(
                            compact: widget.compact,
                            composer: true,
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
                      ),
                      const SizedBox(width: AppSpacing.m),
                      AppTutorComposerButton(
                        tooltip: widget.responding
                            ? l10n.tutorPause
                            : l10n.tutorSend,
                        onPressed: widget.responding
                            ? widget.onStop
                            : _submitText,
                        icon: widget.responding
                            ? AppIcons.pause
                            : AppIcons.send,
                        primary: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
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

  Widget _tile(InputChoice choice) => AppOptionTile(
    tutor: true,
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
              (constraints.maxWidth + AppSpacing.xl) ~/
              (context.scaled(AppSizes.optionTileMinWidth) + AppSpacing.xl);
          final fitted = fit.clamp(1, choices.length);
          // Four choices use a balanced two-by-two grid instead of an orphan row.
          final columns = choices.length == 4 && fitted == 3 ? 2 : fitted;
          final width =
              (constraints.maxWidth - AppSpacing.xl * (columns - 1)) / columns;
          return Wrap(
            spacing: AppSpacing.xl,
            runSpacing: AppSpacing.xl,
            children: [
              for (final choice in choices)
                SizedBox(width: width, child: _tile(choice)),
            ],
          );
        },
      );
    }
    // The existing action area owns scrolling for the AI-provided choices.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final choice in choices) ...[
          _tile(choice),
          const SizedBox(height: AppSpacing.s),
        ],
      ],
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
    return AppTutorQuickAction(
      // 未解锁时也允许点击：网关会回复原因，学生能看到为什么还不能看
      onPressed: hint.exhausted ? null : onPressed,
      icon: AppIcons.hint,
      emphasis: true,
      label: l10n.tutorHintButton(hint.nextLevel),
      helper: !hint.available ? lockedText : null,
    );
  }
}
