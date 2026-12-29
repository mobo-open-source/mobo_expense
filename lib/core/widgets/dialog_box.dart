import 'dart:async';

import 'package:flutter/material.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:hugeicons/hugeicons.dart';
import '../constants/constants.dart';
import '../utils/responsive.dart';

dialogBox(BuildContext context, String title, Widget icon, Widget child) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return Dialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.isCompactWidth ? 16 : 24,
          vertical: 24,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: ConstrainedBox(
          // Bounds the dialog's width so the button Row's Expanded children
          // get a consistent width during both the intrinsic-size pass and
          // the actual layout pass — without this, an unconstrained Dialog
          // lets the two passes disagree and the Row overflows.
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(context.isCompactWidth ? 18 : 25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  /// ICON CIRCLE
                  Container(
                    height: 60,
                    width: 60,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.amber.shade700.withOpacity(0.25)
                          : Colors.amber.shade700.withOpacity(0.25),
                      shape: BoxShape.circle,
                    ),
                    child: icon,
                  ),

                  const SizedBox(height: 20),

                  /// TITLE
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: MoboText.h3.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),

                  const SizedBox(height: 10),

                  /// CONTENT
                  DefaultTextStyle(
                    style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                    child: child,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The cancel/confirm button row for a [dialogBox] confirmation. Buttons
/// share the row equally and scale with text size, matching the sizing
/// [showBackDialog] uses so confirmation dialogs stay visually consistent.
///
/// [onConfirm] may be async. While the future it returns is pending, the
/// confirm button stays brand-coloured and swaps its label for a white wave of
/// dots and [loadingLabel] (the rental app's submit-button loading state),
/// Cancel is disabled, and taps are ignored — so the work happens *in the
/// button*, with no separate loading popup.
Widget dialogActionButtons(
  BuildContext context, {
  required String cancelLabel,
  required VoidCallback onCancel,
  required String confirmLabel,
  required FutureOr<void> Function() onConfirm,
  String? loadingLabel,
  Key? cancelKey,
  Key? confirmKey,
}) {
  return DialogActionButtons(
    cancelLabel: cancelLabel,
    onCancel: onCancel,
    confirmLabel: confirmLabel,
    onConfirm: onConfirm,
    loadingLabel: loadingLabel,
    cancelKey: cancelKey,
    confirmKey: confirmKey,
  );
}

class DialogActionButtons extends StatefulWidget {
  const DialogActionButtons({
    super.key,
    required this.cancelLabel,
    required this.onCancel,
    required this.confirmLabel,
    required this.onConfirm,
    this.loadingLabel,
    this.cancelKey,
    this.confirmKey,
  });

  final String cancelLabel;
  final VoidCallback onCancel;
  final String confirmLabel;
  final FutureOr<void> Function() onConfirm;
  final String? loadingLabel;
  final Key? cancelKey;
  final Key? confirmKey;

  @override
  State<DialogActionButtons> createState() => _DialogActionButtonsState();
}

class _DialogActionButtonsState extends State<DialogActionButtons> {
  bool _busy = false;

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onConfirm();
    } finally {
      // The dialog (and this widget) is usually gone by now: a successful
      // action navigates away from it.
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scale = context.moboTextScale;
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 44 * scale,
            child: OutlinedButton(
              key: widget.cancelKey,
              style: OutlinedButton.styleFrom(
                // The dialog's own surface, so it doesn't glare in dark mode.
                backgroundColor: Theme.of(context).brightness == Brightness.dark
                    ? Colors.grey[850]
                    : Colors.white,
                side: const BorderSide(color: primaryColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _busy ? null : widget.onCancel,
              child: _dialogButtonLabel(
                widget.cancelLabel,
                MoboText.normal.copyWith(color: primaryColor),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 44 * scale,
            child: ElevatedButton(
              key: widget.confirmKey,
              style: ElevatedButton.styleFrom(
                backgroundColor: MoboColor.redColor,
                // Blocked while working, but still brand-coloured: it is the
                // thing doing the job.
                disabledBackgroundColor: MoboColor.redColor,
                disabledForegroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _busy ? null : _confirm,
              child: _busy
                  ? DialogButtonLoading(
                      label: widget.loadingLabel ?? widget.confirmLabel,
                    )
                  : _dialogButtonLabel(
                      widget.confirmLabel,
                      // Same style as the Cancel label beside it.
                      MoboText.normal.copyWith(color: Colors.white),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A button's working state: the wave of dots in place of the icon, beside a
/// bold label — the same look as `submitButton`'s loading state.
class DialogButtonLoading extends StatelessWidget {
  const DialogButtonLoading({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        LoadingAnimationWidget.staggeredDotsWave(color: Colors.white, size: 18),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: MoboText.h3.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

Widget _dialogButtonLabel(String label, TextStyle style) {
  return FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}
