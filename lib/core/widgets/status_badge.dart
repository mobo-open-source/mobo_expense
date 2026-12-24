import 'package:flutter/material.dart';

/// The one status colour map for expense and payment states, so the list card,
/// the details header and the payment slip cannot drift apart. Colours are
/// mobo Billing's status palette.
Color statusColorFor(String? state) {
  switch (state?.toLowerCase().trim()) {
    case 'approved':
    case 'posted':
    case 'paid':
    case 'done':
    case 'reconciled':
      return const Color(0xFF00A63E);
    case 'draft':
      return const Color(0xFF3B82F6);
    case 'submitted':
      return const Color(0xFFF97316);
    case 'refused':
    case 'rejected':
    case 'cancel':
    case 'canceled':
    case 'cancelled':
      return const Color(0xFFEF4444);
    case 'reported':
      return const Color(0xFF6366F1);
    case 'in_payment':
    case 'in_process':
    case 'sent':
      return const Color(0xFF8B5CF6);
    default:
      return const Color(0xFF6B7280);
  }
}

/// The status colour as it reads on a dark surface. Billing keeps lighter
/// variants of its status colours for dark backgrounds (its `successIcon`,
/// `infoIcon`, `warningIcon`, `errorIcon`); the other statuses here (purple,
/// indigo, grey) get the same treatment by raising their lightness.
Color statusColorOnDark(Color color) {
  switch (color.toARGB32()) {
    case 0xFF00A63E:
      return const Color(0xFF4ADE80);
    case 0xFF3B82F6:
      return const Color(0xFF60A5FA);
    case 0xFFF97316:
      return const Color(0xFFFBBF24);
    case 0xFFEF4444:
      return const Color(0xFFF87171);
  }
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness(hsl.lightness.clamp(0.68, 0.8)).toColor();
}

/// mobo Billing's status badge: the status colour as text over a 12% tint of
/// itself (20% in dark mode, with a lighter text colour), 10 x 4 padding, 18 radius, 11px w600.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? statusColorOnDark(color) : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
          color: textColor,
        ),
      ),
    );
  }
}
