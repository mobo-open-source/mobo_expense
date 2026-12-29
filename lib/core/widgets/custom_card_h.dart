import 'package:flutter/material.dart';

/// A titled card: padded header row, a divider that runs edge to edge, then
/// the padded body. Mirrors the sales app's `_buildProfessionalCard`
/// (Create Quotation) so both apps share the same card geometry.
class customCardWithHeading extends StatelessWidget {
  final String heading;
  final Widget child;

  /// Padding around [child]. The default suits label-and-field forms (a label's
  /// line box adds a few px above its glyphs, so the bottom gets 4 extra to
  /// look equal). Content with its own internal padding, like radio rows,
  /// passes its own.
  final EdgeInsetsGeometry bodyPadding;

  const customCardWithHeading(
    this.heading,
    this.child, {
    super.key,
    this.bodyPadding = const EdgeInsets.fromLTRB(16, 16, 16, 20),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        // Centred (no vertical offset) so the shadow sits evenly above and
        // below the card instead of filling the gap underneath it.
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black26
                : Colors.black.withValues(alpha: 0.07),
            blurRadius: 12,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              heading,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.grey[900],
                letterSpacing: -0.3,
              ),
            ),
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.grey[700] : Colors.grey[200],
          ),
          Padding(padding: bodyPadding, child: child),
        ],
      ),
    );
  }
}
