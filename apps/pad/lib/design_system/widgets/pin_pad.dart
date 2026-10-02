import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_button.dart';

/// 数字 PIN 输入盘（家长模式）。输错后由外部通过 GlobalKey 调用 [PinPadState.clear]。
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.onCompleted,
    this.length = 4,
    this.errorText,
    this.enabled = true,
    this.backspaceLabel = 'Backspace',
  });

  final ValueChanged<String> onCompleted;
  final int length;
  final String? errorText;
  final bool enabled;
  final String backspaceLabel;

  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> {
  String _value = '';

  void clear() => setState(() => _value = '');

  void _press(String digit) {
    if (!widget.enabled || _value.length >= widget.length) return;
    setState(() => _value += digit);
    if (_value.length == widget.length) widget.onCompleted(_value);
  }

  void _backspace() {
    if (_value.isEmpty) return;
    setState(() => _value = _value.substring(0, _value.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.length; i++)
              AnimatedContainer(
                duration: context.motion(AppMotion.fast),
                curve: AppMotion.standard,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
                width: AppSizes.pinDot,
                height: AppSizes.pinDot,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _value.length
                      ? scheme.primary
                      : Colors.transparent,
                  border: Border.all(
                    color: scheme.outline,
                    width: AppSizes.borderStrong,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(
          height: AppSizes.buttonMedium,
          child: Center(
            child: widget.errorText == null
                ? null
                : Text(
                    widget.errorText!,
                    style: context.textStyles.bodyMedium?.copyWith(
                      color: scheme.error,
                    ),
                  ),
          ),
        ),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          ['', '0', '<'],
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final key in row) _key(context, key)],
          ),
      ],
    );
  }

  Widget _key(BuildContext context, String key) {
    const size = AppSizes.pinKey;
    if (key.isEmpty) {
      return const SizedBox(
        width: size + AppSpacing.l,
        height: size + AppSpacing.l,
      );
    }
    final isBackspace = key == '<';
    if (isBackspace) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.s),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: AppIconButton(
              onPressed: widget.enabled ? _backspace : null,
              tooltip: widget.backspaceLabel,
              icon: AppIcons.backspace,
            ),
          ),
        ),
      );
    }
    // 圆形数字键：沿用"浅底"按钮的配色和禁用态，只改形状、尺寸和字号
    final theme = Theme.of(context);
    final keyStyle = AppButtonStyles.resolve(
      forui: context.theme,
      scheme: theme.colorScheme,
      colors: theme.extension<AppColors>()!,
      textStyle: context.textStyles.headlineSmall!,
      kind: AppButtonKind.tonal,
      tone: AppTone.brand,
      constraints: const BoxConstraints.tightFor(width: size, height: size),
      padding: EdgeInsets.zero,
      iconSize: AppIconSizes.m,
      shape: const CircleBorder(),
    );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s),
      child: SizedBox.square(
        dimension: size,
        child: FButton(
          style: keyStyle,
          onPress: widget.enabled ? () => _press(key) : null,
          child: Text(key),
        ),
      ),
    );
  }
}
