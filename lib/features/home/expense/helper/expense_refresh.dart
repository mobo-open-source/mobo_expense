import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../provider/common_provider.dart';
import '../../../../provider/expense_provider.dart';
import '../../../../provider/user_provider.dart';

/// Re-reads everything that shows expense figures, after one has changed.
///
/// Creating, editing, deleting, submitting, approving, refusing, resetting,
/// posting, splitting or paying an expense all move the same numbers: the
/// list, the dashboard totals, the approval queue and every report. Each call
/// site used to rebuild its own combination of refreshes, and they had drifted
/// — an edit reloaded only the list, a popup action reloaded the list and the
/// dashboard, and nothing at all reloaded the reports.
///
/// The reports are invalidated rather than refetched: they are seven
/// `read_group` calls, and their tabs re-read whenever their data is empty, so
/// the cost is paid when one is actually opened.
Future<void> refreshAfterExpenseChange(BuildContext context) async {
  final expense = context.read<ExpenseProvider>();
  final common = context.read<CommonProvider>();
  final isAdmin = context.read<UserProvider>().isAdmin;

  common.invalidateReports();
  expense.emptyApproval();

  // Dashboard totals and the company figures behind them.
  await expense.getExpenses(context, isAdmin);

  // The list, as it is currently being shown.
  if (expense.isGrouped) {
    await expense.loadGroups(filter: common.domain, admin: isAdmin);
  } else {
    await expense.loadExpenses(
      filter: common.domain,
      admin: isAdmin,
      reset: true,
    );
  }

  if (isAdmin) {
    await expense.loadExpensesApproval(
      isApproved: true,
      admin: true,
      reset: true,
    );
  }
}
