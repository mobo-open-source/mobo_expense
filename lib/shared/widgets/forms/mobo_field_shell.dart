import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/app_theme.dart';

/// Neutral fill behind a closed field, and the hairline that separates the
/// parts of an open panel.
const Color moboInputFill = Color(0xFFF2F4F6);
const Color moboDivider = Color(0xFFE0E0E0);
const Color moboDarkDivider = Color(0xFF424242);

/// The pale wash of the primary colour used behind selected rows and chips.
const Color moboPrimaryTint = Color(0xFFFCE7EE);

/// Error state for a field's border and message.
const Color moboErrorRed = Color(0xFFEF4444);

/// Surface behind an open panel in dark mode, lifted off the page background.
const Color moboDarkPopupSurface = Color(0xFF2C2C2E);

Color moboTextPrimary(bool isDark) =>
    isDark ? Colors.white : const Color(0xFF101010);

Color moboTextSecondary(bool isDark) =>
    isDark ? Colors.grey[400]! : const Color(0xFF666666);

/// The label above a field.
class MoboFieldLabel extends StatelessWidget {
  const MoboFieldLabel(this.text, {super.key, this.isRequired = false});

  final String text;
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      // The label and its required marker are separate Texts rather than one
      // rich span: that keeps the label findable by its own words, which a
      // span reading "Name *" is not.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: GoogleFonts.manrope(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : const Color(0xFF7F7F7F),
            ),
          ),
          if (isRequired)
            Text(
              ' *',
              style:
                  GoogleFonts.manrope(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ).copyWith(
                    color: const Color(0xFFF44336),
                    fontWeight: FontWeight.bold,
                  ),
            ),
        ],
      ),
    );
  }
}

/// The closed-field chrome shared by the select fields: a rounded, filled
/// container whose border picks up the primary colour while the field is open
/// and the error colour when it is invalid.
class MoboFieldShell extends StatelessWidget {
  const MoboFieldShell({
    super.key,
    required this.child,
    this.label,
    this.isRequired = false,
    this.onTap,
    this.errorText,
    this.isFocused = false,
    this.padding,
  });

  final Widget child;

  /// Inner padding; defaults to 16 horizontal, 10 vertical.
  final EdgeInsetsGeometry? padding;
  final String? label;
  final bool isRequired;
  final VoidCallback? onTap;
  final String? errorText;

  /// Draws the focus border. Controls that manage their own open/closed state
  /// (the select fields' dropdown) pass this instead of relying on a
  /// [FocusNode].
  final bool isFocused;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasError = errorText != null;

    final Color borderColor = hasError
        ? moboErrorRed
        : isFocused
        ? AppTheme.primaryColor
        : Colors.transparent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) MoboFieldLabel(label!, isRequired: isRequired),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 50),
            alignment: Alignment.centerLeft,
            padding:
                padding ??
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: isDark ? const Color(0xFF2C2C2C) : moboInputFill,
              border: Border.all(color: borderColor, width: 1.5),
            ),
            child: child,
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              errorText!,
              style: const TextStyle(color: moboErrorRed, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

/// The search box inside an open select panel — the same filled, rounded shape
/// as [MoboFieldShell], with a focus border of its own.
class MoboSearchField extends StatefulWidget {
  const MoboSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hintText = 'Search...',
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hintText;

  @override
  State<MoboSearchField> createState() => _MoboSearchFieldState();
}

class _MoboSearchFieldState extends State<MoboSearchField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: isDark ? const Color(0xFF2C2C2C) : moboInputFill,
        border: Border.all(
          color: _focusNode.hasFocus
              ? AppTheme.primaryColor
              : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        onChanged: widget.onChanged,
        style: TextStyle(fontSize: 14, color: moboTextPrimary(isDark)),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          hintText: widget.hintText,
          hintStyle: TextStyle(fontSize: 14, color: moboTextSecondary(isDark)),
          prefixIcon: Icon(
            Icons.search,
            size: 20,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 40),
        ),
      ),
    );
  }
}
