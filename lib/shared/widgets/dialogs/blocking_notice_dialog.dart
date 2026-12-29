import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// The shared shell behind the login flow's two blocking notices —
/// "Module Missing" and "Access Denied".
///
/// [onClose] runs after the dialog has been popped. Callers reached mid-flow
/// (adding a second account) use it to pop back to where that flow started,
/// instead of leaving the user on a form they can never submit.
Future<void> showBlockingNoticeDialog(
  BuildContext context, {
  required String title,
  required String message,
  String actionLabel = 'OK',
  VoidCallback? onClose,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final primary = Theme.of(context).primaryColor;
  final surface = isDark ? const Color(0xFF1E1E1E) : Colors.white;
  final textPrimary = isDark ? Colors.white : const Color(0xFF101010);
  final textSecondary = isDark ? Colors.white70 : const Color(0xFF666666);

  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: surface,
      surfaceTintColor: surface,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HugeIcon(
            icon: HugeIcons.strokeRoundedAlertCircle,
            color: primary,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: textPrimary,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: TextStyle(fontSize: 15, height: 1.5, color: textSecondary),
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onClose?.call();
            },
            child: Text(
              actionLabel,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
        ),
      ],
    ),
  );
}
