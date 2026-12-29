import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Primary action button matching the reference app's login/submit button:
/// 48px tall, 12px radius, flat black fill, grey disabled state, Manrope 14
/// bold label, and the label replaced by an inline spinner while [isLoading].
Widget buttonWidget({
  required VoidCallback onclick,
  required String title,
  required bool clickable,
  required bool isLoading,
  Color? color,
}) {
  return Builder(
    builder: (context) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return Container(
        constraints: const BoxConstraints(
          minWidth: 400,
          maxWidth: 600,
          minHeight: 48,
        ),
        child: ElevatedButton(
          onPressed: (isLoading || !clickable) ? null : onclick,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            disabledBackgroundColor: isDark
                ? const Color(0xFF616161)
                : const Color(0xFF9E9E9E),
            disabledForegroundColor: Colors.white,
            overlayColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  title,
                  style: GoogleFonts.manrope(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      );
    },
  );
}
