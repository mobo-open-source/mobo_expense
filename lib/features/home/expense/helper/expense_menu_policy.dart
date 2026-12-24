import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/utils/odoo_version.dart';

/// An entry the expense-detail popup menu can offer.
///
/// The [value] strings are what `gettingSelected` in `pop_up_menu_action.dart`
/// switches on, so they are part of this file's contract with that handler.
enum ExpenseMenuAction {
  /// Odoo 17/18 only: `hr.expense.action_submit_expenses`, which puts the
  /// expense on a report (an `hr.expense.sheet`). Odoo 19 has no reports.
  createReport('report'),

  /// Odoo 19: `hr.expense.action_submit`. Odoo 17/18: the report's
  /// `action_submit_sheet`, which Odoo labels "Submit to Manager".
  submit('submit'),

  approve('approve'),
  refuse('refuse'),
  reset('reset'),

  /// Odoo 19: `hr.expense.action_post`. Odoo 18: `action_sheet_move_post`.
  /// Odoo 17: `action_sheet_move_create`. Odoo 20 has none: approving creates
  /// the journal entry itself, and accounting posts it from the entry.
  postJournal('postJournal'),

  split('split'),
  delete('delete');

  const ExpenseMenuAction(this.value);

  final String value;
}

/// Which actions Odoo itself would offer for an expense, per server version,
/// state and the app's role.
///
/// Every rule below is taken from the `invisible` conditions on the buttons in
/// Odoo's own expense form header, plus the `@api.ondelete` guards and the
/// `ir.rule` records that decide what a plain employee may write — so an entry
/// only appears in the menu when tapping it can actually succeed.
///
/// The two workflows differ fundamentally:
///
/// * **Odoo 19 and 20** dropped `hr.expense.sheet`. The expense carries the
///   whole workflow itself: `draft → submitted → approved → posted →
///   in_payment → paid`, plus `refused`. Odoo 20 additionally creates the
///   journal entry when an expense is approved (and pays a company-paid one on
///   the spot), so there is no "Post Journal Entries" step left on the expense.
/// * **Odoo 17 and 18** keep the workflow on the report
///   (`hr.expense.sheet`: `draft → submit → approve → post → done`, plus
///   `cancel`) and mirror it onto the expense as `draft → reported →
///   submitted → approved → done`, plus `refused`. `approved` covers *two*
///   report states — `approve` and `post` — which is why [sheetState] is
///   needed to tell "ready to post" from "already posted".
class ExpenseMenuPolicy {
  const ExpenseMenuPolicy._();

  /// Expense states from which Odoo 19 refuses to delete
  /// (`hr.expense._unlink_except_approved`).
  static const Set<String> _odoo19Undeletable = {
    'approved',
    'posted',
    'in_payment',
    'paid',
  };

  /// Expense states from which Odoo 17/18 refuse to delete
  /// (`hr.expense._unlink_except_posted_or_approved`).
  static const Set<String> _sheetUndeletable = {'approved', 'done'};

  /// The menu for [state], newest-first in Odoo's own button order.
  ///
  /// [odooMajor] is the server's major version; an unknown version is treated
  /// as the report-based workflow, matching how the rest of the app reads
  /// [OdooVersion.isAtLeast].
  ///
  /// [sheetState] is the `hr.expense.sheet` state, needed only on 17/18 and
  /// only when [state] is `approved`.
  ///
  /// [isAdmin] is this app's Expenses *Administrator* role. It stands in for
  /// the two group checks Odoo's own buttons make — Team Approver for
  /// approve/refuse, and accounting rights for posting and for resetting a
  /// posted entry — because the Administrator group implies the approver ones
  /// and is the only role this app grants those screens to.
  /// [productHasCost] is the expense's own `product_has_cost`. Odoo hides its
  /// Split button behind `product_has_cost` on 17, 18 and 19 alike, because a
  /// category with a fixed price makes every split line's amount readonly —
  /// leaving a wizard that can be opened but never balanced.
  static List<ExpenseMenuAction> actionsFor({
    required String state,
    required bool isAdmin,
    int? odooMajor,
    String? sheetState,
    bool productHasCost = false,
  }) {
    final actions = (odooMajor != null && odooMajor >= 19)
        ? _odoo19(state, isAdmin, canPost: odooMajor < 20)
        : _reportWorkflow(state, sheetState, isAdmin, odooMajor);

    if (productHasCost) actions.remove(ExpenseMenuAction.split);
    return actions;
  }

  /// The expense-level workflow of Odoo 19 and later.
  ///
  /// [canPost] is whether the expense itself can be posted, which only Odoo 19
  /// allows. Everything else — buttons, record rules, ondelete guard — is the
  /// same in 20, whose form header differs from 19's only by having dropped
  /// that button.
  static List<ExpenseMenuAction> _odoo19(
    String state,
    bool isAdmin, {
    required bool canPost,
  }) {
    final actions = <ExpenseMenuAction>[];

    // A plain employee may only unlink their own *draft* expenses: the
    // `ir_rule_hr_expense_employee_not_draft` rule withdraws create/write/
    // unlink on everything else. An administrator is limited only by the
    // ondelete guard.
    final canDelete = isAdmin
        ? !_odoo19Undeletable.contains(state)
        : state == 'draft';
    if (canDelete) actions.add(ExpenseMenuAction.delete);

    switch (state) {
      case 'draft':
        // Submit and Split are both offered to everyone: Odoo shows Split to
        // non-approvers precisely in this state.
        actions.addAll([ExpenseMenuAction.submit, ExpenseMenuAction.split]);

      case 'submitted':
        if (isAdmin) {
          actions.addAll([
            ExpenseMenuAction.approve,
            ExpenseMenuAction.refuse,
            ExpenseMenuAction.reset,
            ExpenseMenuAction.split,
          ]);
        } else {
          // `_compute_can_reset` lets an employee reset their own expense
          // while it is still draft or submitted, and `_do_reset_approval`
          // writes with sudo, so the record rule does not block it.
          actions.add(ExpenseMenuAction.reset);
        }

      case 'approved':
        if (isAdmin) {
          actions.addAll([
            if (canPost) ExpenseMenuAction.postJournal,
            ExpenseMenuAction.refuse,
            ExpenseMenuAction.reset,
            ExpenseMenuAction.split,
          ]);
        }

      // A posted or paid expense can only be undone, and only by someone with
      // accounting rights — Odoo hides Reset from everyone else in exactly
      // these states.
      case 'posted' || 'in_payment' || 'paid':
        if (isAdmin) actions.add(ExpenseMenuAction.reset);

      case 'refused':
        // Reset is the way back for an approver; a plain employee's
        // `can_reset` has already lapsed by this point.
        if (isAdmin) actions.add(ExpenseMenuAction.reset);
    }

    return actions;
  }

  static List<ExpenseMenuAction> _reportWorkflow(
    String state,
    String? sheetState,
    bool isAdmin,
    int? odooMajor,
  ) {
    final actions = <ExpenseMenuAction>[];

    // Odoo 17/18 let an employee unlink their own expense while it is still
    // draft or reported (`ir_rule_hr_expense_employee`); the ondelete guard
    // stops everyone at approved and done.
    final canDelete = isAdmin
        ? !_sheetUndeletable.contains(state)
        : state == 'draft' || state == 'reported';
    if (canDelete) actions.add(ExpenseMenuAction.delete);

    switch (state) {
      case 'draft':
        // Split disappears the moment the expense joins a report, which is
        // what the `invisible="sheet_id or product_has_cost"` on Odoo's own
        // Split button says.
        actions.addAll([
          ExpenseMenuAction.createReport,
          ExpenseMenuAction.split,
        ]);

      case 'reported':
        // The report exists but has not been sent yet: "Submit to Manager".
        actions.add(ExpenseMenuAction.submit);

      case 'submitted':
        if (isAdmin) {
          actions.addAll([
            ExpenseMenuAction.approve,
            ExpenseMenuAction.refuse,
            ExpenseMenuAction.reset,
          ]);
        } else {
          // `_compute_can_reset` on the report is true for the employee it
          // belongs to, and Odoo shows Reset to non-accountants in every
          // state but draft, post and done.
          actions.add(ExpenseMenuAction.reset);
        }

      case 'approved':
        // The one ambiguous state: the report is either waiting to be posted
        // ('approve') or already posted ('post').
        final isPosted = sheetState == 'post';
        if (isPosted) {
          if (isAdmin) actions.add(ExpenseMenuAction.reset);
        } else if (isAdmin) {
          actions.addAll([
            ExpenseMenuAction.postJournal,
            ExpenseMenuAction.refuse,
            ExpenseMenuAction.reset,
          ]);
        } else {
          actions.add(ExpenseMenuAction.reset);
        }

      case 'done':
        // Paid. Odoo 18 lets accounting reset from here; Odoo 17 does not —
        // there, "Reset to Draft" is bound to the report's `post` state alone
        // and disappears once it is paid.
        if (isAdmin && odooMajor != 17) actions.add(ExpenseMenuAction.reset);

      case 'refused':
        actions.add(ExpenseMenuAction.reset);
    }

    return actions;
  }

  /// The label Odoo puts on this action's button, which differs for [submit]:
  /// Odoo 19 submits the expense, 17/18 submit the report to a manager.
  static String labelFor(ExpenseMenuAction action, {int? odooMajor}) {
    final isOdoo19OrLater = odooMajor != null && odooMajor >= 19;
    return switch (action) {
      ExpenseMenuAction.createReport => 'Create Report',
      ExpenseMenuAction.submit =>
        isOdoo19OrLater ? 'Submit' : 'Submit to Manager',
      ExpenseMenuAction.approve => 'Approve',
      ExpenseMenuAction.refuse => 'Refuse',
      ExpenseMenuAction.reset => 'Reset',
      ExpenseMenuAction.postJournal => 'Post Journal',
      ExpenseMenuAction.split => 'Split',
      ExpenseMenuAction.delete => 'Delete',
    };
  }
}

/// The widget key for [action]'s menu item.
///
/// These names are not decorative: the app's widget tests look items up by
/// them (`report`, `submit`, `approving`, `journal_19`, `reset_key`, …), and
/// the same action carries a different name depending on the version and state
/// it appears in. Everything else falls back to a generated name.
Key expenseMenuItemKey(
  ExpenseMenuAction action, {
  required int? odooMajor,
  required String state,
}) {
  final isOdoo19OrLater = odooMajor != null && odooMajor >= 19;

  if (!isOdoo19OrLater) {
    return Key(switch (action) {
      ExpenseMenuAction.delete => 'popupdelete',
      ExpenseMenuAction.createReport => 'report',
      ExpenseMenuAction.submit => 'submit',
      ExpenseMenuAction.approve => 'approving',
      ExpenseMenuAction.refuse => 'refusing',
      ExpenseMenuAction.reset => 'resetting',
      ExpenseMenuAction.postJournal => 'journal_sheet',
      ExpenseMenuAction.split => 'split_sheet',
    });
  }

  return Key(switch (action) {
    ExpenseMenuAction.delete => 'popupdelete',
    ExpenseMenuAction.submit => 'submit_19',
    ExpenseMenuAction.approve => 'approve_19',
    ExpenseMenuAction.refuse => state == 'submitted' ? 'refuse_19' : 'refuse',
    ExpenseMenuAction.reset => switch (state) {
      'submitted' => 'reset_19',
      'approved' => 'reset_key',
      _ => 'reset_$state',
    },
    ExpenseMenuAction.postJournal => 'journal_19',
    // Never `split`: that key belongs to the confirm button of the split
    // dialog this item opens.
    ExpenseMenuAction.split =>
      state == 'approved' ? 'split_approval' : 'split_19',
    ExpenseMenuAction.createReport => 'report',
  });
}

/// The icon Odoo's own button carries, as close as this icon set gets.
/// Hugeicons describes an icon as its JSON path data, hence the list type.
List<List<dynamic>> expenseMenuItemIcon(ExpenseMenuAction action) =>
    switch (action) {
      ExpenseMenuAction.delete => HugeIcons.strokeRoundedDelete02,
      ExpenseMenuAction.createReport => HugeIcons.strokeRoundedUpload04,
      ExpenseMenuAction.submit => HugeIcons.strokeRoundedUpload04,
      ExpenseMenuAction.approve => HugeIcons.strokeRoundedTick01,
      ExpenseMenuAction.refuse => HugeIcons.strokeRoundedCancel01,
      ExpenseMenuAction.reset => HugeIcons.strokeRoundedResetPassword,
      ExpenseMenuAction.postJournal => HugeIcons.strokeRoundedBook04,
      ExpenseMenuAction.split => HugeIcons.strokeRoundedPathfinderDivide,
    };
