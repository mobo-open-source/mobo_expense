import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/app_theme.dart';
import 'mobo_field_shell.dart';

class CustomTextField extends StatelessWidget {
  final TextEditingController controller;
  final String labelText;
  final String? hintText;
  final String? Function(String?)? validator;
  final bool isDark;
  final bool showBorder;
  final TextInputType? keyboardType;
  final int? maxLines;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final bool isRequired;

  const CustomTextField({
    required this.controller,
    required this.labelText,
    this.hintText,
    this.validator,
    this.isDark = false,
    this.showBorder = false,
    this.keyboardType,
    this.maxLines = 1,
    this.suffixIcon,
    this.onChanged,
    this.isRequired = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final family = GoogleFonts.manrope().fontFamily;
    final borderColor = showBorder
        ? (isDark ? moboDarkDivider : moboDivider)
        : Colors.transparent;
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: labelText,
            style: TextStyle(
              fontFamily: family,
              fontWeight: FontWeight.w400,
              color: isDark ? Colors.white70 : const Color(0xFF939BA6),
            ),
            children: isRequired
                ? const [
                    TextSpan(
                      text: ' *',
                      style: TextStyle(color: Color(0xFFF44336)),
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          style: TextStyle(
            fontFamily: family,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : const Color(0xFF101010),
          ),
          controller: controller,
          onChanged: onChanged,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          keyboardType: keyboardType ?? TextInputType.text,
          maxLines: maxLines,
          cursorColor: AppTheme.primaryColor,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(
              fontFamily: family,
              fontWeight: FontWeight.w400,
              color: isDark ? Colors.white38 : const Color(0xFF939BA6),
              fontStyle: FontStyle.italic,
              fontSize: 14,
            ),
            prefixText: '',
            suffixIcon: suffixIcon,
            border: border(borderColor, 1),
            enabledBorder: border(borderColor, 1),
            focusedBorder: border(AppTheme.primaryColor, 1.5),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : moboInputFill,
          ),
          validator: validator,
        ),
      ],
    );
  }
}
