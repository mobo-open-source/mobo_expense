import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/services/expense_services.dart';

/// The rule the whole app hangs on: a plain user's queries are restricted to
/// their own expenses, whatever else is in the domain.
void main() {
  test('a plain user is scoped to their own expenses', () {
    expect(ExpenseServices.scopeToViewer(const [], isAdmin: false, uid: 5), [
      ['employee_id.user_id', '=', 5],
    ]);
  });

  test('the scope survives a filter, which is where it used to be lost', () {
    expect(
      ExpenseServices.scopeToViewer(
        const [
          ['state', '=', 'draft'],
        ],
        isAdmin: false,
        uid: 5,
      ),
      [
        ['employee_id.user_id', '=', 5],
        ['state', '=', 'draft'],
      ],
    );
  });

  test('it brackets correctly in front of an OR', () {
    // Leading leaves are ANDed with whatever follows, so the OR stays intact.
    expect(
      ExpenseServices.scopeToViewer(
        const [
          '|',
          ['state', '=', 'draft'],
          ['state', '=', 'submitted'],
        ],
        isAdmin: false,
        uid: 5,
      ),
      [
        ['employee_id.user_id', '=', 5],
        '|',
        ['state', '=', 'draft'],
        ['state', '=', 'submitted'],
      ],
    );
  });

  test('an administrator is not scoped', () {
    expect(
      ExpenseServices.scopeToViewer(
        const [
          ['state', '=', 'draft'],
        ],
        isAdmin: true,
        uid: 5,
      ),
      [
        ['state', '=', 'draft'],
      ],
    );
  });

  test('an unknown user is left unscoped rather than guessed at', () {
    // Odoo's own record rules are the backstop here.
    expect(
      ExpenseServices.scopeToViewer(const [], isAdmin: false, uid: null),
      isEmpty,
    );
  });
}
