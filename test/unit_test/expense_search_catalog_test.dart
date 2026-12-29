import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/expense/helper/expense_search_catalog.dart';

/// Filters and domains taken from `hr_expense_view_search` in each version's
/// own `hr_expense/views/hr_expense_views.xml`.
void main() {
  test('every version starts on the filter Odoo ticks for you', () {
    // The Expenses action sets `search_default_my_*expenses` on 17, 18 and 19.
    expect(
      ExpenseSearchCatalog.defaultFilterIds(odooMajor: 19, isAdmin: true),
      {'my_open_expenses'},
    );
    expect(
      ExpenseSearchCatalog.defaultFilterIds(odooMajor: 18, isAdmin: true),
      {'my_expenses'},
    );
    // A plain user's list is already their own.
    expect(
      ExpenseSearchCatalog.defaultFilterIds(odooMajor: 19, isAdmin: false),
      isEmpty,
    );
  });

  List<dynamic> domain19(List<String> ids, {int uid = 5}) =>
      ExpenseSearchCatalog.buildDomain(
        selectedFilterIds: ids,
        uid: uid,
        odooMajor: 19,
        isApprover: true,
      );

  group('catalog', () {
    test('19 filters on payment mode and its own states', () {
      final ids = ExpenseSearchCatalog.filters(
        odooMajor: 19,
        isApprover: true,
      ).map((f) => f.id);

      expect(ids, containsAll(['by_company', 'by_employee', 'to_pay']));
      // 19 renamed the filter Odoo ticks by default.
      expect(ids, contains('my_open_expenses'));
      // These belong to the report workflow, which 19 dropped.
      expect(ids, isNot(contains('no_report')));
    });

    test('17 and 18 filter on the report instead', () {
      for (final major in [17, 18]) {
        final ids = ExpenseSearchCatalog.filters(
          odooMajor: major,
          isApprover: true,
        ).map((f) => f.id);

        expect(ids, containsAll(['no_report', 'to_submit', 'refused']));
        expect(ids, isNot(contains('by_company')), reason: '$major');
      }
    });

    test('My Team is offered only to an approver, as in Odoo', () {
      expect(
        ExpenseSearchCatalog.filters(
          odooMajor: 19,
          isApprover: false,
        ).map((f) => f.id),
        isNot(contains('my_team_expenses')),
      );
    });

    test('grouping by department is offered only where the field exists', () {
      expect(
        ExpenseSearchCatalog.groupBys(odooMajor: 19).map((g) => g.field),
        contains('department_id'),
      );
      expect(
        ExpenseSearchCatalog.groupBys(odooMajor: 18).map((g) => g.field),
        isNot(contains('department_id')),
      );
    });
  });

  group('role', _roleTests);

  group('domain composition', () {
    test('nothing selected is an empty domain', () {
      expect(domain19([]), isEmpty);
    });

    test('a single-leaf filter is just its leaf', () {
      expect(domain19(['draft']), [
        ['state', '=', 'draft'],
      ]);
    });

    test('a multi-leaf filter keeps its leaves ANDed', () {
      expect(domain19(['to_pay']), [
        ['state', '=', 'approved'],
        ['payment_mode', '=', 'own_account'],
      ]);
    });

    test('two filters in one section are ORed', () {
      // Odoo's separators put these in the same group, so picking both widens
      // the list rather than narrowing it to nothing.
      expect(domain19(['draft', 'submitted']), [
        '|',
        ['state', '=', 'draft'],
        ['state', '=', 'submitted'],
      ]);
    });

    test('three in one section need two ORs', () {
      expect(domain19(['draft', 'submitted', 'approved']), [
        '|',
        '|',
        ['state', '=', 'draft'],
        ['state', '=', 'submitted'],
        ['state', '=', 'approved'],
      ]);
    });

    test('a multi-leaf filter is bracketed before being ORed', () {
      expect(domain19(['draft', 'to_pay']), [
        '|',
        ['state', '=', 'draft'],
        '&',
        ['state', '=', 'approved'],
        ['payment_mode', '=', 'own_account'],
      ]);
    });

    test('filters from different sections are ANDed', () {
      expect(domain19(['my_open_expenses', 'draft']), [
        ['employee_id.user_id', '=', 5],
        ['state', '=', 'draft'],
      ]);
    });

    test('the date range is ANDed on top of the filters', () {
      final domain = ExpenseSearchCatalog.buildDomain(
        selectedFilterIds: const ['draft'],
        uid: 5,
        odooMajor: 19,
        isApprover: true,
        dateFrom: '2026-01-01',
        dateTo: '2026-01-31',
      );

      expect(domain, [
        ['state', '=', 'draft'],
        ['date', '>=', '2026-01-01'],
        ['date', '<=', '2026-01-31'],
      ]);
    });

    test('one end of the range on its own is enough', () {
      expect(
        ExpenseSearchCatalog.buildDomain(
          selectedFilterIds: const [],
          uid: 5,
          odooMajor: 19,
          isApprover: true,
          dateFrom: '2026-01-01',
        ),
        [
          ['date', '>=', '2026-01-01'],
        ],
      );
    });

    test('a filter the server does not have is ignored', () {
      // "Paid by Company" does not exist on 18, so asking for it there must
      // not put a 19-only leaf into the domain.
      expect(
        ExpenseSearchCatalog.buildDomain(
          selectedFilterIds: const ['by_company'],
          uid: 5,
          odooMajor: 18,
          isApprover: true,
        ),
        isEmpty,
      );
    });
  });

  group('Odoo 20', () {
    test('ticks Action Required next to My Expenses, as the action does', () {
      // `search_default_my_open_expenses` and `search_default_action_required`.
      expect(
        ExpenseSearchCatalog.defaultFilterIds(odooMajor: 20, isAdmin: true),
        {'my_open_expenses', 'action_required'},
      );
      expect(
        ExpenseSearchCatalog.defaultFilterIds(odooMajor: 20, isAdmin: false),
        isEmpty,
      );
      // Older releases are untouched.
      for (final major in [18, 19]) {
        expect(
          ExpenseSearchCatalog.defaultFilterIds(
            odooMajor: major,
            isAdmin: true,
          ),
          hasLength(1),
          reason: '$major',
        );
      }
    });

    test('adds Action Required, which 19 does not have', () {
      List<String> ids(int major) => ExpenseSearchCatalog.filters(
        odooMajor: major,
        isApprover: true,
      ).map((f) => f.id).toList();

      expect(ids(20), contains('action_required'));
      expect(ids(19), isNot(contains('action_required')));
      expect(ids(18), isNot(contains('action_required')));
      // Everything 19 offers is still there.
      expect(ids(20), containsAll(ids(19)));
    });

    test('Action Required is everything not yet paid or refused', () {
      final domain = ExpenseSearchCatalog.buildDomain(
        selectedFilterIds: ['action_required'],
        uid: 5,
        odooMajor: 20,
        isApprover: true,
      );
      expect(domain, [
        [
          'state',
          'not in',
          ['paid', 'refused'],
        ],
      ]);
    });

    test('keeps its own separator group, so it narrows rather than widens', () {
      // Odoo draws a <separator/> on either side of the filter, which makes it
      // AND with "To Submit" instead of OR-ing into it.
      final domain = ExpenseSearchCatalog.buildDomain(
        selectedFilterIds: ['action_required', 'draft'],
        uid: 5,
        odooMajor: 20,
        isApprover: true,
      );
      expect(domain, [
        [
          'state',
          'not in',
          ['paid', 'refused'],
        ],
        ['state', '=', 'draft'],
      ]);
    });

    test('every filter still sits in a labelled section', () {
      final labels = ExpenseSearchCatalog.sectionLabels(odooMajor: 20);
      for (final filter in ExpenseSearchCatalog.filters(
        odooMajor: 20,
        isApprover: true,
      )) {
        expect(labels, contains(filter.section), reason: filter.id);
      }
    });

    test('groups by Reimbursement', () {
      List<String> fields(int major) => ExpenseSearchCatalog.groupBys(
        odooMajor: major,
      ).map((g) => g.field).toList();

      expect(fields(20), contains('payment_mode'));
      expect(fields(19), isNot(contains('payment_mode')));
      expect(fields(18), isNot(contains('payment_mode')));
      // It keeps 19's department grouping.
      expect(fields(20), contains('department_id'));
    });
  });
}

/// The app's own rule, on top of Odoo's: a plain user sees their own expenses
/// and nothing else, so the panel does not offer them choices about whose.
void _roleTests() {
  test('a plain user is offered no "whose expenses" filters', () {
    final ids = ExpenseSearchCatalog.filters(
      odooMajor: 19,
      isApprover: false,
      isAdmin: false,
    ).map((f) => f.id);

    expect(ids, isNot(contains('my_open_expenses')));
    expect(ids, isNot(contains('my_team_expenses')));
    // The state filters are still theirs to use.
    expect(ids, contains('draft'));
  });

  test('a plain user cannot group by employee', () {
    // Every group would carry their own name.
    expect(
      ExpenseSearchCatalog.groupBys(
        odooMajor: 19,
        isAdmin: false,
      ).map((g) => g.field),
      isNot(contains('employee_id')),
    );
    expect(
      ExpenseSearchCatalog.groupBys(
        odooMajor: 19,
        isAdmin: true,
      ).map((g) => g.field),
      contains('employee_id'),
    );
  });

  test('a filter a plain user cannot see contributes nothing', () {
    expect(
      ExpenseSearchCatalog.buildDomain(
        selectedFilterIds: const ['my_team_expenses'],
        uid: 5,
        odooMajor: 19,
        isApprover: false,
        isAdmin: false,
      ),
      isEmpty,
    );
  });
}
