import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../forui/superellipse_input_border.dart';
import '../layout/content_scaffold.dart';
import '../tokens.dart';

/// 统一的输入框：白底 + 细边框，聚焦时品牌蓝粗边框（输入框必须一眼看出来）。
///
/// 外观来自主题；多行输入用 [maxLines] / [minLines]。页面里不直接用 `TextField` / `FTextField`。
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
    return FTextField(
      style: composer || AppSoftSurfaceScope.of(context)
          ? context.theme.textFieldStyles.lg.copyWith(
              color: FVariants(
                AppSoftSurfaceScope.of(context)
                    ? Theme.of(context).colorScheme.surfaceContainerLowest
                    : Colors.transparent,
                variants: const {},
              ),
              border: FVariants(
                const SuperellipseInputBorder(
                  borderRadius: AppRadii.pill,
                  borderSide: BorderSide.none,
                ),
                variants: {
                  [
                    FTextFieldVariantConstraint.focused,
                  ]: SuperellipseInputBorder(
                    borderRadius: AppRadii.pill,
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                },
              ),
              constraints: const BoxConstraints(
                minHeight: AppSizes.buttonLarge,
              ),
              contentPadding: const EdgeInsetsGeometryDelta.value(
                EdgeInsets.symmetric(
                  horizontal: AppSpacing.l,
                  vertical: AppSpacing.m,
                ),
              ),
            )
          : const FTextFieldStyleDelta.context(),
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
