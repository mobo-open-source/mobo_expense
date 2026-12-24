import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static const Color primaryColor = Color(0xFFC03355);
  static const Color secondaryColor = Color(0xFFffffff);

  /// Palette tokens (style guide §1). Widgets go through these rather than
  /// raw Material colours.
  static const Color dark = Color(0xFF101010);
  static const Color white = Color(0xFFFFFFFF);
  static const Color lightGrey = Color(0xFFF3F3F3);
  static const Color scaffoldBackground = Color(0xFFFAFAFA);
  static const Color textPrimary = Color(0xFF101010);
  static const Color textSecondary = Color(0xFF666666);
  static const Color divider = Color(0xFFE0E0E0);
  static const Color shadow = Color(0x1A000000);

  /// Dark-theme surfaces.
  static const Color darkScaffoldBackground = Color(0xFF181A20);
  static const Color darkSurface = Color(0xFF1E1E1E);

  static ThemeData lightTheme = ThemeData(
    brightness: Brightness.light,
    primaryColor: primaryColor,
    fontFamily: GoogleFonts.manrope().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.light,
      primary: primaryColor,
      secondary: secondaryColor,
    ),
    scaffoldBackgroundColor: const Color(0xFFF5F7FA),
    appBarTheme: const AppBarTheme(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primaryColor, width: 2),
      ),
    ),
  );

  static ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    primaryColor: primaryColor,
    fontFamily: GoogleFonts.manrope().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.dark,
      primary: primaryColor,
      secondary: secondaryColor,
    ),
    scaffoldBackgroundColor: const Color(0xFF181A20),
    appBarTheme: const AppBarTheme(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primaryColor, width: 2),
      ),
    ),
  );
}

/// Semantic colours for every status/stage indicator (style guide §1).
///
/// Status text and chips read from here rather than inventing a colour per
/// screen, so the same stage looks the same everywhere.
class StatusColors {
  const StatusColors._();

  /// approved, done, posted, won, paid, planned
  static const Color green = Color(0xFF00A63E);

  /// sent, qualified, in-progress/proposal
  static const Color blue = Color(0xFF3B82F6);

  /// draft
  static const Color orange = Color(0xFFF97316);

  /// cancelled, lost
  static const Color red = Color(0xFFEF4444);

  /// locked/done — the secondary "complete" state
  static const Color teal = Color(0xFF14B8A6);

  /// unknown/default fallback
  static const Color grey = Color(0xFF6B7280);

  /// The canonical status badge (§10): no border, 18px radius, the status
  /// colour at 12% in light mode and a flat white wash in dark.
  static Widget buildStatusBadge(
    BuildContext context,
    String label,
    Color statusColor,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.15)
            : statusColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : statusColor,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

/// Depth tokens (style guide §3). Material `elevation` stays at 0 everywhere;
/// depth comes only from these explicit shadows.
class AppShadows {
  const AppShadows._();

  /// Standard "flat card" shadow — list items, list-style cards, form cards.
  static const BoxShadow cardShadow = BoxShadow(
    color: Color(0x0D000000),
    offset: Offset(0, 6),
    blurRadius: 16,
    spreadRadius: 2,
  );

  /// "Panel" shadow — bigger surfaces like chart containers and dashboard
  /// sections.
  static BoxShadow panelShadow(bool isDark) => BoxShadow(
    color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.08),
    blurRadius: 12,
    offset: const Offset(0, 4),
  );

  /// Soft shadow for pill-shaped search bars only.
  static const BoxShadow searchShadow = BoxShadow(
    color: Color(0x0A000000),
    offset: Offset(3, 11),
    blurRadius: 8.5,
    spreadRadius: -3,
  );
}

/// A categorical palette for charts — pie slices, bar series — built from the
/// app's own brand and semantic colours (the [StatusColors] used for every
/// status badge) rather than an arbitrary grab-bag of Material colours.
///
/// Each entry in [categorical] is a genuinely different hue, in the order the
/// app's colour system defines them: brand primary, then green, blue,
/// orange, red, teal, grey. A darker and a lighter tint of each follow only
/// after every hue has appeared once, so two adjacent pie slices are never
/// "the same colour, slightly different" — the thing a pie chart most needs
/// and the thing raw Material colours (`Colors.cyan` next to
/// `Colors.cyanAccent`, `Colors.red` next to `Colors.redAccent`) kept getting
/// wrong.
class ChartPalette {
  const ChartPalette._();

  static const List<Color> _base = [
    AppTheme.primaryColor,
    StatusColors.green,
    StatusColors.blue,
    StatusColors.orange,
    StatusColors.red,
    StatusColors.teal,
    StatusColors.grey,
  ];

  /// A tint (towards white) or shade (towards black) of [color]. Positive
  /// [amount] lightens, negative darkens; both are clamped to keep the result
  /// clearly still "that" colour rather than washed out to white or crushed
  /// to black.
  static Color _adjust(Color color, double amount) {
    final target = amount > 0 ? Colors.white : Colors.black;
    return Color.lerp(color, target, amount.abs().clamp(0.0, 0.45))!;
  }

  /// Twenty-one colours: the seven base hues, then each one 30% darker, then
  /// each one 30% lighter. Long enough that even a category-heavy report
  /// (company-wise, employee-wise) does not visibly repeat a colour, and
  /// [PieChartWidget] still wraps safely with `%` if one somehow does.
  static final List<Color> categorical = [
    ..._base,
    for (final color in _base) _adjust(color, -0.3),
    for (final color in _base) _adjust(color, 0.3),
  ];
}
