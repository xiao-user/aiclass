import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../forui/superellipse_input_border.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

/// 统一的输入框：填充式，**不描边**（03 第 2.7 节）。
///
/// 底色取所在层的下一层——放在块里是嵌入层，直接放在画布上是块层——所以永远比周围
/// 深（或浅）一档，一眼看得出来；聚焦时是 2 dp 品牌蓝焦点环（可达性例外），
/// 出错时是纠正浅底加红色提示文字。
/// [composer]：放在带练输入条的胶囊里，自己不画底。
///
/// 多行输入用 [maxLines] / [minLines]。页面里不直接用 `TextField` / `FTextField`。
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helper,
    this.errorText,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.enabled = true,
    this.obscureText = false,
    this.inputFormatters,
    this.textAlign = TextAlign.start,
    this.prefix,
    this.suffix,
    this.compact = false,
    this.composer = false,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;

  /// 输入框下面的说明文字。
  final String? helper;
  final String? errorText;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;
  final bool obscureText;
  final List<TextInputFormatter>? inputFormatters;
  final TextAlign textAlign;
  final Widget? prefix;
  final Widget? suffix;
  final bool compact;
  final bool composer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = composer ? AppPalette.transparent : context.nestedFill;
    final radius = composer ? AppRadii.pill : AppRadii.control;
    SuperellipseInputBorder border([Color? ring]) => SuperellipseInputBorder(
      borderRadius: radius,
      borderSide: ring == null
          ? BorderSide.none
          : BorderSide(color: ring, width: AppSizes.borderStrong),
    );
    final base = composer || !compact
        ? context.theme.textFieldStyles.lg
        : context.theme.textFieldStyles.md;
    final style = base.copyWith(
      color:
          FVariants<
            FTextFieldVariantConstraint,
            FTextFieldVariant,
            Color?,
            Delta
          >(
            fill,
            variants: {
              [FTextFieldVariantConstraint.disabled]: context.theme.colors
                  .disable(fill),
              if (!composer)
                [FTextFieldVariantConstraint.error]: scheme.errorContainer,
            },
          ),
      border:
          FVariants<
            FTextFieldVariantConstraint,
            FTextFieldVariant,
            InputBorder,
            Delta
          >(
            border(),
            variants: {
              [FTextFieldVariantConstraint.focused]: border(scheme.primary),
              [
                FTextFieldVariantConstraint.error.and(
                  FTextFieldVariantConstraint.focused,
                ),
              ]: border(
                scheme.error,
              ),
            },
          ),
      constraints: composer
          ? const BoxConstraints(minHeight: AppSizes.buttonLarge)
          : null,
      contentPadding: composer
          ? const EdgeInsetsGeometryDelta.value(
              EdgeInsets.symmetric(
                horizontal: AppSpacing.l,
                vertical: AppSpacing.m,
              ),
            )
          : null,
    );
    return FTextField(
      style: style,
      control: FTextFieldControl.managed(
        controller: controller,
        onChange: onChanged == null ? null : (value) => onChanged!(value.text),
      ),
      size: compact ? FTextFieldSizeVariant.md : FTextFieldSizeVariant.lg,
      label: label == null ? null : Text(label!),
      hint: hint,
      description: helper == null ? null : Text(helper!),
      error: errorText == null ? null : Text(errorText!),
      maxLength: maxLength,
      maxLines: maxLines,
      minLines: minLines,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onSubmit: onSubmitted,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      obscureText: obscureText,
      inputFormatters: inputFormatters,
      textAlign: textAlign,
      prefixBuilder: prefix == null
          ? null
          : (context, style, variants) => prefix!,
      suffixBuilder: suffix == null
          ? null
          : (context, style, variants) => suffix!,
      // 清除按钮：输入框里的字少时不需要，学生用的是触控
      clearable: (_) => false,
    );
  }
}
