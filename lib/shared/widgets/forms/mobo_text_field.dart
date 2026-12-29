import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/utils/amount.dart';
import '../../../core/theme/app_theme.dart';
import 'mobo_field_shell.dart';

/// The standard text field (§6).
///
/// The same filled, 12px-rounded shell the select fields use — transparent
/// border at rest, primary while focused, error red when invalid — with the
/// label above and the error message below as its own `Text` rather than
/// `InputDecoration.errorText`, so the field's height does not jump when a
/// message appears.
class MoboTextField extends StatefulWidget {
  const MoboTextField({
    super.key,
    required this.controller,
    this.label,
    this.isRequired = false,
    this.hintText,
    this.errorText,
    this.helperText,
    this.keyboardType,
    this.inputFormatters,
    this.readOnly = false,
    this.maxLines = 1,
    this.textAlign = TextAlign.start,
    this.prefix,
    this.onChanged,
    this.validator,
    this.autovalidateMode = AutovalidateMode.onUserInteraction,
  });

  final TextEditingController controller;
  final String? label;
  final bool isRequired;
  final String? hintText;
  final String? errorText;

  /// Quiet note under the field — why it is read-only, for instance.
  final String? helperText;

  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool readOnly;

  /// More than one turns the field into a multi-line box, for notes and
  /// guidelines.
  final int maxLines;

  final TextAlign textAlign;

  /// Leading adornment inside the shell, such as a currency symbol.
  final Widget? prefix;

  final ValueChanged<String>? onChanged;

  /// Runs against the controller's current text, so a value set in code — not
  /// just typed — is validated too. Returning a message shows it under the
  /// field and fails the enclosing [Form].
  final FormFieldValidator<String>? validator;

  /// Defaults to re-checking as the user types, so a field that has already
  /// been flagged clears itself as soon as it is fixed.
  final AutovalidateMode autovalidateMode;

  @override
  State<MoboTextField> createState() => _MoboTextFieldState();
}

class _MoboTextFieldState extends State<MoboTextField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    /// A FormField rather than a bare TextField, so required fields actually
    /// fail `Form.validate()` instead of being marked required in the label
    /// and then accepted anyway.
    return FormField<String>(
      initialValue: widget.controller.text,
      autovalidateMode: widget.autovalidateMode,

      /// Validated against the controller, not the FormField's own value: the
      /// two drift apart whenever the text is set in code.
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (field) {
        final errorText = widget.errorText ?? field.errorText;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.label != null)
              MoboFieldLabel(widget.label!, isRequired: widget.isRequired),
            MoboFieldShell(
              isFocused: _focusNode.hasFocus,
              errorText: errorText,
              padding: widget.maxLines > 1
                  ? const EdgeInsets.all(16)
                  : const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  if (widget.prefix != null) ...[
                    widget.prefix!,
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focusNode,
                      readOnly: widget.readOnly,
                      maxLines: widget.maxLines,
                      keyboardType: widget.keyboardType,
                      inputFormatters: widget.inputFormatters,
                      textAlign: widget.textAlign,

                      /// Flutter only closes the keyboard on an outside tap on
                      /// desktop; on Android and iOS the field has to ask.
                      onTapOutside: (_) => _focusNode.unfocus(),
                      onChanged: (value) {
                        field.didChange(value);
                        widget.onChanged?.call(value);
                      },
                      cursorColor: AppTheme.primaryColor,
                      textAlignVertical: widget.maxLines > 1
                          ? null
                          : TextAlignVertical.center,
                      style: GoogleFonts.manrope(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: widget.readOnly
                            ? moboTextSecondary(isDark)
                            : (isDark ? Colors.white : Colors.black),
                      ),
                      decoration: InputDecoration(
                        // Every state, not just the default: a null
                        // `focusedBorder` falls back to the theme's, which
                        // paints a second 2px outline inside the shell that
                        // already draws this field's border.
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        hintText: widget.hintText,
                        hintStyle: GoogleFonts.manrope(
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: isDark ? Colors.grey[600] : Colors.grey[400],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (errorText == null && widget.helperText != null)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text(
                  widget.helperText!,
                  style: TextStyle(
                    fontSize: 12,
                    color: moboTextSecondary(isDark),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The validators forms in this app reach for, so "required" reads and behaves
/// the same everywhere.
class MoboValidators {
  const MoboValidators._();

  /// Fails on empty or whitespace-only input.
  static FormFieldValidator<String> required(String fieldName) {
    return (value) =>
        (value ?? '').trim().isEmpty ? '$fieldName is required' : null;
  }

  /// Fails on empty input, and on anything that is not a number.
  static FormFieldValidator<String> requiredNumber(String fieldName) {
    return (value) {
      final text = (value ?? '').trim();
      if (text.isEmpty) return '$fieldName is required';
      if (parseAmount(text) == null) {
        return 'Enter a valid number';
      }
      return null;
    };
  }

  /// Passes empty input, and fails on anything that is not a number — for a
  /// field that may be left blank but must not hold something unreadable.
  static FormFieldValidator<String> optionalNumber() {
    return (value) {
      final text = (value ?? '').trim();
      if (text.isEmpty) return null;
      return parseAmount(text) == null ? 'Enter a valid number' : null;
    };
  }
}
