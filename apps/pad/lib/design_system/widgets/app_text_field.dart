import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../forui/superellipse_input_border.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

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
      clearable: (_) => false,
    );
  }
}
