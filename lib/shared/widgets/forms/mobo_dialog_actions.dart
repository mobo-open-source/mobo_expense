import 'package:flutter/material.dart';

import 'mobo_field_shell.dart';

/// The app's two-button action pair.
///
/// A row of two [Expanded] buttons with a 12px gap: the left an outlined
/// dismiss ("Cancel"/"Discard"), the right a filled confirm ("Save"/"Log
/// Out"). Both are 48 tall at radius 12, and both take the brand colour —
/// the outlined one as its border and label, the filled one as its ground.
///
/// Every dialog and form footer should route through this rather than
/// hand-rolling the pair. Equal widths matter: a text-only dismiss next to a
/// filled confirm reads as the lesser of two unequal things rather than a
/// genuine choice.
class MoboDialogActions extends StatelessWidget {
  final String cancelLabel;
  final String confirmLabel;

  /// Shown on the confirm button while [isSubmitting] is true.
  final String? submittingLabel;

  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final bool isSubmitting;

  /// Paints the confirm button in the error colour. Use for an action that
  /// destroys data — not merely for one that is final, like signing out.
  final bool isDestructive;

  /// Identify the buttons for tests that drive a specific sheet or dialog.
  final Key? cancelKey;
  final Key? confirmKey;

  const MoboDialogActions({
    super.key,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.submittingLabel,
    this.onCancel,
    this.onConfirm,
    this.isSubmitting = false,
    this.isDestructive = false,
    this.cancelKey,
    this.confirmKey,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final confirmColor = isDestructive ? moboErrorRed : primary;

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton(
              key: cancelKey,
              onPressed: isSubmitting ? null : onCancel,
              style: OutlinedButton.styleFrom(
                foregroundColor: primary,
                side: BorderSide(color: primary, width: 1.5),
                padding: const EdgeInsets.symmetric(
                  vertical: 13,
                  horizontal: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _ActionLabel(cancelLabel),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 48,
            child: ElevatedButton(
              key: confirmKey,
              onPressed: isSubmitting ? null : onConfirm,
              style: ElevatedButton.styleFrom(
                elevation: 0,
                shadowColor: Colors.transparent,
                backgroundColor: confirmColor,
                foregroundColor: Colors.white,
                // Shared disabled style: grey[400] light / grey[700] dark,
                // white label.
                disabledBackgroundColor: isDark
                    ? const Color(0xFF616161)
                    : const Color(0xFF9E9E9E),
                disabledForegroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  vertical: 13,
                  horizontal: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : _ActionLabel(confirmLabel),
            ),
          ),
        ),
      ],
    );
  }
}

/// A label that shrinks to fit its button instead of wrapping to a second
/// line. Half a dialog's width at a large font scale is not always enough for
/// a word like "Confirm", and a wrapped label breaks the 48px button.
class _ActionLabel extends StatelessWidget {
  final String label;
  const _ActionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }
}
