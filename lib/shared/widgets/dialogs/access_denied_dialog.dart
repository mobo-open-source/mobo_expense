import 'package:flutter/material.dart';

import '../../../core/services/expense_access_service.dart';
import 'blocking_notice_dialog.dart';

/// Displays a blocking "Access Denied" dialog for an account that cannot use
/// this app: a portal user, an internal user whose Expenses privilege is
/// "No", or one the server refuses `hr.expense` outright.
///
/// [denial] picks the heading and the explanation, so each case names itself
/// rather than being reported as a generic missing right — the heading is
/// what tells an administrator which of the three to go and fix.
Future<void> showAccessDeniedDialog(
  BuildContext context, {
  required AccessDenial denial,
  String actionLabel = 'OK',
  VoidCallback? onClose,
}) {
  return showBlockingNoticeDialog(
    context,
    title: switch (denial) {
      AccessDenial.portalUser => 'Access Denied — Portal User',
      AccessDenial.noExpenseRole => 'Access Denied — No Expenses Access',
      AccessDenial.noExpenseAccess => 'Access Denied',
    },
    message: denial.message,
    actionLabel: actionLabel,
    onClose: onClose,
  );
}
