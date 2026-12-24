import '../../services/currency_symbol.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../constants/constants.dart';

class analyticCardWidget extends StatelessWidget {
  final String title;
  final String amount;
  final bool dollar;
  final String sub;
  final Color color;

  const analyticCardWidget({
    super.key,
    required this.title,
    required this.amount,
    required this.dollar,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(right: 16, top: 4, bottom: 4),
      child: Container(
        width: 250,

        // The title's line box adds a few px of leading above its glyphs while
        // the bar below is exact, so the top inset is trimmed to make the gap
        // above the text look equal to the gap under the bar.
        padding: EdgeInsets.fromLTRB(20, 17, 20, 20),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : Colors.white,
          borderRadius: BorderRadius.circular(MoboRadius.card),
          // The CRM app's dark card: grey[850] with a grey[700] 1px outline.
          border: isDark
              ? Border.all(color: Colors.grey[700]!, width: 1)
              : null,
          // The Billing app's metric-card edge: a tight 2px spread with a
          // soft blur, which reads as a hairline rather than a glow.
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black26 : Colors.black.withOpacity(0.05),
              blurRadius: isDark ? 3 : 4,
              spreadRadius: isDark ? 3 : 2,
              offset: isDark ? Offset.zero : const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,

          children: [
            Text(
              title,
              style: GoogleFonts.manrope(
                fontSize: 13,
                color: isDark ? Colors.grey.shade300 : Colors.grey.shade600,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
                height: 1.2,
              ),
            ),

            CompanyCurrency(
              builder: (context, symbol) => Text(
                "${dollar ? "≈" : " "} ${symbol.isEmpty ? '' : '$symbol '}$amount",
                style: MoboText.h2.copyWith(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: isDark ? Colors.white : Colors.grey.shade900,
                ),
              ),
            ),
            Text(
              sub,
              style: GoogleFonts.manrope(
                fontSize: 11,
                color: isDark ? Colors.grey.shade400 : Colors.grey.shade500,
                fontWeight: FontWeight.w500,
                height: 1.3,
              ),
            ),
            Container(
              height: 3,
              width: 40,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
