import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';
import '../../domain/practice_models.dart';

/// 选择题的作答区：整块可点的选项。判分之后，对的亮绿、学生选错的变珊瑚橙并抖一下，其余退后。
class ChoiceAnswerArea extends StatelessWidget {
  const ChoiceAnswerArea({
    super.key,
    required this.problem,
    required this.selected,
    required this.onSelect,
    this.check,
    this.locked = false,
  });

  final Problem problem;

  /// 学生选的选项 key（小写）。
  final String? selected;
  final ValueChanged<String> onSelect;

  /// 判分结果：有了就进入"反馈"外观。
  final CheckResult? check;

  /// 提交中或已判分：不能再改。
  final bool locked;

  /// 从"B. 内容"这样的标准答案里取出选项字母。
  static String? correctKeyOf(String answerLabel) =>
      RegExp(r'^\s*([A-Za-z])\s*[.．、]')
          .firstMatch(answerLabel)
          ?.group(1)
          ?.toLowerCase();

  @override
  Widget build(BuildContext context) {
    final correctKey = check == null ? null : correctKeyOf(check!.answerLabel);
    OptionVisual visualOf(String key) {
      if (check == null) {
        return key == selected ? OptionVisual.selected : OptionVisual.idle;
      }
      if (key == correctKey) return OptionVisual.correct;
      if (key == selected) return OptionVisual.wrong;
      return OptionVisual.dimmed;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, option) in problem.options.indexed) ...[
          AppOptionTile(
            roomy: true,
            letter: option.key.toUpperCase(),
            content: MathText(option.text),
            visual: visualOf(option.key.toLowerCase()),
            onTap: locked ? null : () => onSelect(option.key.toLowerCase()),
            semanticsLabel:
                '${option.key.toUpperCase()}，${option.text.replaceAll(r'$', '')}',
          ),
          if (index < problem.options.length - 1)
            const SizedBox(height: AppSpacing.s),
        ],
      ],
    );
  }
}

/// 填空题、解答题的作答区：一个输入框，加几个常用的数学符号。
class TextAnswerArea extends StatelessWidget {
  const TextAnswerArea({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmit,
    this.locked = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  final bool locked;

  static const _symbols = ['−', '/', '√', 'π', '²', '°', '(', ')'];

  void _insert(String symbol) {
    final value = controller.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    controller.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, symbol),
      selection: TextSelection.collapsed(
        offset: selection.start + symbol.length,
      ),
    );
    onChanged(controller.text);
    focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.practiceAnswerWidth,
            ),
            child: AppTextField(
              compact: true,
              controller: controller,
              focusNode: focusNode,
              enabled: !locked,
              hint: l10n.practiceAnswerHint,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              textInputAction: TextInputAction.done,
              onChanged: onChanged,
              onSubmitted: (_) => onSubmit(),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final symbol in _symbols)
              AppChip(
                label: symbol,
                onPressed: locked ? null : () => _insert(symbol),
              ),
          ],
        ),
      ],
    );
  }
}

/// 学生输入的是不是一个普通的数（整数、小数、分数，带不带单位）：
/// 是就按数值判，否则按式子判。
AnswerKind answerKindOfText(String raw) =>
    RegExp(r'^[-−+]?[\d.,/\s]+[^\d]{0,3}$').hasMatch(raw.trim())
    ? AnswerKind.number
    : AnswerKind.expression;
