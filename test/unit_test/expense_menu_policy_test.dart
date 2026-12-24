import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/expense/helper/expense_menu_policy.dart';

/// Every expectation below is the set of buttons Odoo's own expense form shows
/// for that version, state and role — see the `invisible` conditions in
/// `hr_expense/views/hr_expense_views.xml` and the ondelete/record-rule guards.
void main() {
  List<ExpenseMenuAction> admin19(String state) =>
      ExpenseMenuPolicy.actionsFor(state: state, isAdmin: true, odooMajor: 19);
  List<ExpenseMenuAction> user19(String state) =>
      ExpenseMenuPolicy.actionsFor(state: state, isAdmin: false, odooMajor: 19);
  List<ExpenseMenuAction> admin18(String state, {String? sheetState}) =>
      ExpenseMenuPolicy.actionsFor(
        state: state,
        isAdmin: true,
        odooMajor: 18,
        sheetState: sheetState,
      );
  List<ExpenseMenuAction> user18(String state, {String? sheetState}) =>
      ExpenseMenuPolicy.actionsFor(
        state: state,
        isAdmin: false,
        odooMajor: 18,
        sheetState: sheetState,
      );

  group('Odoo 19 — administrator', () {
    test('draft offers submit and split', () {
      expect(admin19('draft'), [
        ExpenseMenuAction.delete,
        ExpenseMenuAction.submit,
        ExpenseMenuAction.split,
      ]);
    });

    test('submitted offers the full approver set', () {
      expect(admin19('submitted'), [
        ExpenseMenuAction.delete,
        ExpenseMenuAction.approve,
        ExpenseMenuAction.refuse,
        ExpenseMenuAction.reset,
        ExpenseMenuAction.split,
      ]);
    });

    test('approved can be posted, refused, reset or split — never deleted', () {
      expect(admin19('approved'), [
        ExpenseMenuAction.postJournal,
        ExpenseMenuAction.refuse,
        ExpenseMenuAction.reset,
        ExpenseMenuAction.split,
      ]);
    });

    test('posted, in payment and paid can only be reset', () {
      for (final state in ['posted', 'in_payment', 'paid']) {
        expect(admin19(state), [ExpenseMenuAction.reset], reason: state);
      }
    });

    test('refused can be reset or deleted', () {
      expect(admin19('refused'), [
        ExpenseMenuAction.delete,
        ExpenseMenuAction.reset,
      ]);
    });
  });

  group('Odoo 19 — plain user', () {
    test('may submit, split and delete their draft', () {
      expect(user19('draft'), [
        ExpenseMenuAction.delete,
        ExpenseMenuAction.submit,
        ExpenseMenuAction.split,
      ]);
    });

    test('may only take back a submitted expense, not delete it', () {
      // The employee record rule withdraws unlink once the expense leaves
      // draft, but `can_reset` still covers a submitted one.
      expect(user19('submitted'), [ExpenseMenuAction.reset]);
    });

    test('gets nothing on expenses that are past approval', () {
      for (final state in ['approved', 'posted', 'in_payment', 'paid']) {
        expect(user19(state), isEmpty, reason: state);
      }
    });
  });

  group('Odoo 17/18 report workflow — administrator', () {
    test('draft creates a report or splits', () {
      expect(admin18('draft'), [
        ExpenseMenuAction.delete,
        ExpenseMenuAction.createReport,
        ExpenseMenuAction.split,
      ]);
    });

    test('reported submits the report to a manager, and cannot split', () {
      expect(admin18('reported'), [
        ExpenseMenuAction.delete,
        ExpenseMenuAction.submit,
      ]);
    });

    test('submitted offers approve, refuse and reset', () {
      expect(admin18('submitted'), [
        ExpenseMenuAction.delete,
        ExpenseMenuAction.approve,
        ExpenseMenuAction.refuse,
        ExpenseMenuAction.reset,
      ]);
    });

    test('approved-and-unposted can still be posted or refused', () {
      expect(admin18('approved', sheetState: 'approve'), [
        ExpenseMenuAction.postJournal,
        ExpenseMenuAction.refuse,
        ExpenseMenuAction.reset,
      ]);
    });

    test('approved-but-already-posted can only be reset', () {
      // Both report states show on the expense as "approved", which is why
      // the sheet state has to be consulted.
      expect(admin18('approved', sheetState: 'post'), [
        ExpenseMenuAction.reset,
      ]);
    });

    test('paid can be reset on 18 but not on 17', () {
      expect(admin18('done'), [ExpenseMenuAction.reset]);
      expect(
        ExpenseMenuPolicy.actionsFor(
          state: 'done',
          isAdmin: true,
          odooMajor: 17,
        ),
        isEmpty,
      );
    });
  });

  group('Odoo 17/18 report workflow — plain user', () {
    test('may delete while the report has not been submitted', () {
      expect(user18('draft').contains(ExpenseMenuAction.delete), isTrue);
      expect(user18('reported').contains(ExpenseMenuAction.delete), isTrue);
      expect(user18('submitted').contains(ExpenseMenuAction.delete), isFalse);
    });

    test('may reset their own report until it is posted', () {
      expect(user18('submitted'), [ExpenseMenuAction.reset]);
      expect(user18('approved', sheetState: 'approve'), [
        ExpenseMenuAction.reset,
      ]);
      expect(user18('approved', sheetState: 'post'), isEmpty);
      expect(user18('done'), isEmpty);
    });

    test('never sees approve, refuse or post', () {
      for (final state in ['submitted', 'approved', 'done', 'refused']) {
        final actions = user18(state);
        expect(actions.contains(ExpenseMenuAction.approve), isFalse);
        expect(actions.contains(ExpenseMenuAction.refuse), isFalse);
        expect(actions.contains(ExpenseMenuAction.postJournal), isFalse);
      }
    });
  });

  group('labels and keys', () {
    test('submit is named after what each version actually submits', () {
      expect(
        ExpenseMenuPolicy.labelFor(ExpenseMenuAction.submit, odooMajor: 19),
        'Submit',
      );
      expect(
        ExpenseMenuPolicy.labelFor(ExpenseMenuAction.submit, odooMajor: 18),
        'Submit to Manager',
      );
    });

    test('keeps the keys the widget tests look items up by', () {
      expect(
        expenseMenuItemKey(
          ExpenseMenuAction.postJournal,
          odooMajor: 19,
          state: 'approved',
        ).toString(),
        contains('journal_19'),
      );
      expect(
        expenseMenuItemKey(
          ExpenseMenuAction.createReport,
          odooMajor: 18,
          state: 'draft',
        ).toString(),
        contains('report'),
      );
      // Not `split`: that key belongs to the split dialog's confirm button.
      expect(
        expenseMenuItemKey(
          ExpenseMenuAction.split,
          odooMajor: 19,
          state: 'approved',
        ).toString(),
        contains('split_approval'),
      );
    });
  });

  test('an unknown version falls back to the report workflow', () {
    // Matches how the rest of the app reads an unknown version through
    // OdooVersion.isAtLeast.
    expect(
      ExpenseMenuPolicy.actionsFor(state: 'draft', isAdmin: true),
      contains(ExpenseMenuAction.createReport),
    );
  });

  group('Odoo 20', () {
    // Odoo 20's expense form header is Odoo 19's with "Post Journal Entries"
    // removed: approving now creates the journal entry (and pays a company-paid
    // expense outright), and accounting posts it from the entry itself.
    List<ExpenseMenuAction> admin20(String state) =>
        ExpenseMenuPolicy.actionsFor(
          state: state,
          isAdmin: true,
          odooMajor: 20,
        );
    List<ExpenseMenuAction> user20(String state) =>
        ExpenseMenuPolicy.actionsFor(
          state: state,
          isAdmin: false,
          odooMajor: 20,
        );

    test('an approved expense can no longer be posted from the expense', () {
      expect(admin20('approved'), [
        ExpenseMenuAction.refuse,
        ExpenseMenuAction.reset,
        ExpenseMenuAction.split,
      ]);
      expect(admin19('approved'), contains(ExpenseMenuAction.postJournal));
    });

    test('every other state offers exactly what 19 does', () {
      for (final state in [
        'draft',
        'submitted',
        'posted',
        'in_payment',
        'paid',
        'refused',
      ]) {
        expect(admin20(state), admin19(state), reason: 'admin $state');
        expect(user20(state), user19(state), reason: 'user $state');
      }
    });

    test('nobody is ever offered Post Journal', () {
      for (final state in [
        'draft',
        'submitted',
        'approved',
        'posted',
        'in_payment',
        'paid',
        'refused',
      ]) {
        expect(
          admin20(state),
          isNot(contains(ExpenseMenuAction.postJournal)),
          reason: state,
        );
      }
    });

    test('is not mistaken for the report workflow', () {
      expect(admin20('draft'), isNot(contains(ExpenseMenuAction.createReport)));
      expect(
        ExpenseMenuPolicy.labelFor(ExpenseMenuAction.submit, odooMajor: 20),
        'Submit',
      );
    });
  });
}
