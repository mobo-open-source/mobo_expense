import '../../services/currency_symbol.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../utils/responsive.dart';

/// Grid delegate for the dashboard stat cards, matching the mobo Sales
/// "Business Overview" grid (2 columns on phones, 4 on tablets).
///
/// The card height is fixed and grows with the font scale instead of tracking
/// the card width: a width-driven aspect ratio left a narrow card shorter than
/// the amount, a two-line title and a two-line subtitle it has to hold.
SliverGridDelegateWithFixedCrossAxisCount statCardGridDelegate(
  BuildContext context, {
  double spacing = 16,
}) {
  // Same breakpoints as the mobo Sales dashboard: 2 columns on phones,
  // 4 from tablet width up.
  final width = MediaQuery.sizeOf(context).width;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: width >= 768 ? 4 : 2,
    mainAxisSpacing: spacing,
    crossAxisSpacing: spacing,
    mainAxisExtent: 150 * context.moboTextScale,
  );
}

Widget businessCardWidget({
  required BuildContext context,
  required String title,
  required String amount,
  required String subtitle,
  required Widget icon,
  required Color bgColor,
  bool isCurrency = true,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  // Accent colour is the icon's own colour (the tile tint follows it).
  final huge = icon is HugeIcon ? icon : null;
  final accent = huge?.color ?? Colors.grey;
  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: isDark ? Colors.grey[850] : Colors.white,
      borderRadius: BorderRadius.circular(12),
      // The CRM app's dark card outline (grey[700], 1px).
      border: isDark ? Border.all(color: Colors.grey[700]!, width: 1) : null,
      boxShadow: [
        BoxShadow(
          color: isDark
              ? Colors.black.withValues(alpha: 0.15)
              : accent.withValues(alpha: 0.08),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A long total shrinks to fit rather than clipping digits.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: CompanyCurrency(
                  builder: (context, symbol) => Text(
                    isCurrency && symbol.isNotEmpty
                        ? '$symbol $amount'
                        : amount,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.grey[300] : Colors.grey[700],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isDark
                ? accent.withValues(alpha: 0.6)
                : accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: huge != null && isDark
              ? HugeIcon(icon: huge.icon, size: huge.size, color: Colors.white)
              : icon,
        ),
      ],
    ),
  );
}
