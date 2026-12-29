import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// How many filters the user has ticked.
///
/// Count what was ticked, not the length of the generated query — one filter
/// can contribute several clauses.
class ActiveFiltersBadge extends StatelessWidget {
  final int count;
  final ThemeData theme;
  final bool hasGroupBy;

  const ActiveFiltersBadge({
    super.key,
    required this.count,
    required this.theme,
    this.hasGroupBy = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = theme.brightness == Brightness.dark;

    if (count <= 0) {
      // "No filters applied" beside a group-by pill reads as a contradiction.
      if (hasGroupBy) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          'No filters applied',
          style: GoogleFonts.manrope(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
      );
    }

    // The same pill as the mobo Events attendees screen: 10/3 padding, fully
    // rounded (radius 15), inverted in dark mode, text at the theme's 14px.
    // The mobo Events home-screen chip: 36 tall, 12 side padding, fully
    // rounded, 13px w600 text that scales down instead of ellipsising, and
    // inverted (white) in dark mode.
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white : Colors.black,
        borderRadius: BorderRadius.circular(999),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$count Active',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.black : Colors.white,
          ),
        ),
      ),
    );
  }
}
