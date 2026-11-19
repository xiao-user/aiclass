import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import '../domain/problem.dart';

class ChoiceAnswerArea extends StatelessWidget {
  const ChoiceAnswerArea({
    super.key,
    required this.problem,
    required this.selected,
    required this.onSelect,
    this.answerLabel,
    this.locked = false,
  });

  final Problem problem;

  final String? selected;
  final ValueChanged<String> onSelect;

  final String? answerLabel;

  final bool locked;

  static String? correctKeyOf(String answerLabel) =>
      RegExp(r'^\s*([A-Za-z])\s*[.．、]')
          .firstMatch(answerLabel)
          ?.group(1)
          ?.toLowerCase();

  @override
  Widget build(BuildContext context) {
    final correctKey = answerLabel == null ? null : correctKeyOf(answerLabel!);
    OptionVisual visualOf(String key) {
      if (answerLabel == null) {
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

class TextAnswerArea extends StatelessWidget {
  const TextAnswerArea({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmit,
    this.locked = false,
    this.keyboardType = const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
  });

  final TextInputType? keyboardType;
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
              keyboardType: keyboardType,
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
