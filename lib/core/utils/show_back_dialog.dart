import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import '../constants/constants.dart';
import '../widgets/dialog_box.dart';
import 'responsive.dart';

///showing back dialog method

///
/// Two ways to use the confirm button:
///
/// * [function] — the old way: it runs on tap and is expected to close the
///   dialog itself (`Navigator.pop(context, true)`); the caller then does the
///   work after `await showBackDialog(...)` returns.
/// * [onConfirm] — the work itself. The dialog stays open while it runs and the
///   confirm button shows its own loading state ([loadingLabel], default the
///   button's name) instead of a separate loading popup; Cancel is disabled
///   meanwhile. When the work finishes the dialog closes by itself — unless
///   the work already navigated away, which takes the dialog with it. The
///   result is true once the work has run, however it ended; do the work's
///   own error and success handling inside [onConfirm].
Future<bool> showBackDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
  required String leftButtonName,
  required String rightButtonName,
  VoidCallback? function,
  Future<void> Function()? onConfirm,
  String? loadingLabel,
}) async {
  assert(function != null || onConfirm != null);
  final isDark = Theme.of(context).brightness == Brightness.dark;
  var ran = false;

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      final scale = context.moboTextScale;
      return Dialog(
        backgroundColor: isDark ? Colors.grey[850] : Colors.white,
        // Narrow phones get a smaller inset than the 40px default so the
        // two action buttons keep their labels on one line; tablets cap
        // the dialog instead of stretching it across the screen.
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.isCompactWidth ? 16 : 24,
          vertical: 24,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(context.isCompactWidth ? 18 : 25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    height: 60 * scale,
                    width: 60 * scale,

                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.orangeAccent
                          : Colors.amber.shade700.withAlpha(20),
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(12),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedAlert02,
                      color: isDark ? Colors.white : Colors.amber.shade700,
                    ),
                  ),
                  const SizedBox(height: 10),

                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: MoboText.h3.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    style: MoboText.normal.copyWith(
                      color: isDark ? Colors.white : Colors.grey.shade700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),

                  DialogActionButtons(
                    cancelKey: const Key("fail"),
                    confirmKey: const Key("Success"),
                    cancelLabel: leftButtonName,
                    confirmLabel: rightButtonName,
                    loadingLabel: loadingLabel,
                    onCancel: () => Navigator.pop(context, false),
                    onConfirm: () async {
                      if (onConfirm == null) {
                        function!();
                        return;
                      }
                      // Taken before the work: if it navigates away, this
                      // context is gone by the time it returns.
                      final navigator = Navigator.of(context);
                      final route = ModalRoute.of(context);
                      try {
                        ran = true;
                        await onConfirm();
                      } finally {
                        // Close only this dialog's own route, and only if
                        // the work has not already taken it away. It may
                        // not be on top: the work can leave an error
                        // dialog above it.
                        if (route != null &&
                            route.isActive &&
                            navigator.mounted) {
                          if (route.isCurrent) {
                            navigator.pop(true);
                          } else {
                            navigator.removeRoute(route);
                          }
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
  return ran || (result ?? false);
}
