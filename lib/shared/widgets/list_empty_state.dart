import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'empty_state.dart';

/// What a list screen shows when it has nothing to list — the same layout the
/// mobo Rental list screens use.
///
/// A filter narrowing the list to nothing and a genuinely empty list need
/// different words and a different way out, so [isFiltered] picks both.
class MoboListEmptyState extends StatelessWidget {
  const MoboListEmptyState({
    super.key,
    required this.entityPlural,
    required this.isFiltered,
    this.onClearFilters,
    this.onRetry,
    this.errorMessage,
    this.padding = EdgeInsets.zero,
  });

  /// Capitalised and plural: "Expenses".
  final String entityPlural;

  /// True when a filter, group-by or search is in force.
  final bool isFiltered;

  final VoidCallback? onClearFilters;
  final VoidCallback? onRetry;

  /// Set when the list could not be loaded at all. It replaces the "nothing
  /// here" wording, which would otherwise blame the filter or an empty list for
  /// what was really a network or server failure, and offers a retry.
  final String? errorMessage;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final lower = entityPlural.toLowerCase();
    final failed = errorMessage != null;

    // Scrollable so pull-to-refresh still works, and sized to the viewport so
    // the content sits in the middle of the screen, not under the search bar.
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: padding,
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: EmptyState(
                lottieAsset: 'assets/lotties/empty ghost.json',
                icon: Icons.receipt_long_outlined,
                lottieSize: 300,
                title: failed
                    ? 'Could not load $lower'
                    : 'No $entityPlural Found',
                subtitle: failed
                    ? errorMessage
                    : isFiltered
                    ? 'No $lower match your current filter'
                    : 'You have no $lower yet',
                actionLabel: failed || !isFiltered ? 'Retry' : 'Clear Filter',
                onAction: failed || !isFiltered ? onRetry : onClearFilters,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The outlined, label-sized action button under an empty state (Rental's
/// `MoboButton.outlined(expand: false)`).
class EmptyStateButton extends StatelessWidget {
  const EmptyStateButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // Rental reads the brand colour from the theme, not a constant.
    final accent = Theme.of(context).primaryColor;
    final enabled = onPressed != null;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        disabledForegroundColor: accent.withValues(alpha: 0.4),
        backgroundColor: Colors.transparent,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        side: BorderSide(
          color: enabled ? accent : accent.withValues(alpha: 0.4),
          width: 1.5,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }
}
