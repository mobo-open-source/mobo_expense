import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import '../constants/constants.dart';

/// Primary submit button. Matches the reference app's filled action button:
/// 12px radius, 48px min height, flat (no elevation), grey disabled state
/// (grey[400] light / grey[700] dark, white label). While [isLoading] it stays
/// brand-coloured and, like the rental app's submit button, swaps the icon for
/// a white wave of dots and the label for [loadingLabel].
///
/// Kept as a [TextButton] (key `button_container`) because tests inspect it.
Widget submitButton({
  required VoidCallback? onclick,
  required String title,
  bool active = true,
  Color? color,
  Widget? leading,
  bool isLoading = false,
  String? loadingLabel,
  double height = 48,
  double fontSize = 15,
}) {
  return Builder(
    builder: (context) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      // Same disabled colours as the mobo Sales action buttons
      // (Colors.grey[700] dark / Colors.grey[400] light).
      final disabledBg = isDark
          ? const Color(0xFF616161)
          : const Color(0xFFBDBDBD);
      return Container(
        constraints: BoxConstraints(minWidth: 400, minHeight: height),
        child: TextButton(
          key: const Key("button_container"),
          onPressed: (active && !isLoading) ? onclick : null,
          style: TextButton.styleFrom(
            backgroundColor: color ?? MoboColor.redColor,
            foregroundColor: Colors.white,
            // Grey when not ready, but not while working: then the button is
            // blocked yet still the thing doing the job.
            disabledBackgroundColor: isLoading
                ? (color ?? MoboColor.redColor)
                : disabledBg,
            disabledForegroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 13),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading) ...[
                LoadingAnimationWidget.staggeredDotsWave(
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
              ] else if (leading != null)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: leading,
                ),
              Flexible(
                child: Text(
                  isLoading ? (loadingLabel ?? title) : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.manrope(
                    color: Colors.white,
                    fontSize: fontSize,
                    fontWeight: isLoading ? FontWeight.bold : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
