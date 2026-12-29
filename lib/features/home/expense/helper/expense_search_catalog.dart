/// One of Odoo's own search-view filters.
///
/// [section] mirrors the `<separator/>` groups in the search view, because
/// that is what decides how Odoo combines them: filters inside one section are
/// OR-ed together, and the sections are AND-ed with each other. Ticking
/// "To Submit" and "Waiting Approval" widens the list; ticking "My Expenses"
/// as well narrows it.
class ExpenseFilter {
  const ExpenseFilter({
    required this.id,
    required this.label,
    required this.section,
    required this.leaves,
  });

  /// Odoo's own `name` for the filter, kept so the two can be compared.
  final String id;

  /// Odoo's own `string`.
  final String label;

  final int section;

  /// The filter's domain leaves, which are AND-ed with each other.
  final List<List<dynamic>> Function(int uid) leaves;
}

/// A field the list can be grouped by, as offered by the search view's
/// "Group By" menu.
class ExpenseGroupBy {
  const ExpenseGroupBy({
    required this.field,
    required this.label,
    required this.description,
  });

  /// The `group_by` field name handed to `read_group`.
  final String field;
  final String label;
  final String description;
}

/// The filters and group-bys Odoo's `hr.expense` search view defines, per
/// version.
///
/// Taken from `hr_expense/views/hr_expense_views.xml` in each version's own
/// source: `hr_expense_view_search`. The two workflows do not offer the same
/// things — Odoo 19 filters on payment mode and its own states, while 17 and
/// 18 filter on whether the expense is on a report yet — so the list is chosen
/// per server rather than merged. Odoo 20 keeps 19's search view and adds an
/// "Action Required" filter and a "Reimbursement" group-by.
class ExpenseSearchCatalog {
  const ExpenseSearchCatalog._();

  /// True when the server runs the report-based workflow (Odoo 17 and 18).
  static bool _usesReports(int? odooMajor) =>
      odooMajor == null || odooMajor < 19;

  /// Odoo 20 added the "Action Required" filter (everything not yet paid or
  /// refused) and ticks it by default alongside "My Expenses".
  static bool _hasActionRequired(int? odooMajor) =>
      odooMajor != null && odooMajor >= 20;

  /// The states an expense is in once the employee has been reimbursed.
  ///
  /// Odoo 19 splits payment into `in_payment` and `paid`; 17 and 18 have
  /// neither — their paid expense sits in `done`. Asking a 17 or 18 server for
  /// `state = 'paid'` matches nothing at all, which is why the Reimbursement
  /// report came back empty there.
  static List<String> paidStates(int? odooMajor) =>
      _usesReports(odooMajor) ? const ['done'] : const ['in_payment', 'paid'];

  /// Odoo's own name for the "My Expenses" filter, which 19 renamed from
  /// `my_expenses` to `my_open_expenses`.
  static String myExpensesId(int? odooMajor) =>
      _usesReports(odooMajor) ? 'my_expenses' : 'my_open_expenses';

  /// The filters Odoo ticks for you when the Expenses menu opens.
  ///
  /// Every supported version sets `search_default_my_*expenses` on the "My
  /// Expenses" action, so the list starts on your own expenses and you widen
  /// it by removing the filter. Odoo 20 also sets `search_default_action_required`
  /// there. A plain user gets nothing here: their list is already restricted to
  /// their own, and the filter is not offered to them.
  static Set<String> defaultFilterIds({
    required int? odooMajor,
    required bool isAdmin,
  }) => isAdmin
      ? {
          myExpensesId(odooMajor),
          if (_hasActionRequired(odooMajor)) 'action_required',
        }
      : const {};

  /// A heading for each separator group in [filters], keyed by
  /// [ExpenseFilter.section].
  ///
  /// Odoo's search view leaves its `<separator/>` groups unnamed — the web
  /// client draws them as gaps in a dropdown. A sheet of chips has no such
  /// affordance, so each group is named for the question it asks. The middle
  /// group asks a different question per workflow: whether the expense is on
  /// a report yet (17 and 18) or who paid for it (19).
  static Map<int, String> sectionLabels({required int? odooMajor}) =>
      _hasActionRequired(odooMajor)
      ? {0: 'Whose Expenses', 1: 'Needs Attention', 2: 'Paid By', 3: 'Status'}
      : {
          0: 'Whose Expenses',
          1: _usesReports(odooMajor) ? 'Report' : 'Paid By',
          2: 'Status',
        };

  /// The filters to offer.
  ///
  /// [isApprover] gates "My Team", which Odoo shows only to
  /// `hr_expense.group_hr_expense_team_approver`.
  ///
  /// [isAdmin] drops the whole "whose expenses" section for everyone else:
  /// their list is already restricted to their own, so "My Expenses" would
  /// change nothing and "My Team" would promise records the app will not show
  /// them.
  static List<ExpenseFilter> filters({
    required int? odooMajor,
    required bool isApprover,
    bool isAdmin = true,
  }) {
    final common = <ExpenseFilter>[
      if (isAdmin) ...[
        ExpenseFilter(
          id: myExpensesId(odooMajor),
          label: 'My Expenses',
          section: 0,
          leaves: (uid) => [
            ['employee_id.user_id', '=', uid],
          ],
        ),
        if (isApprover)
          ExpenseFilter(
            id: 'my_team_expenses',
            label: 'My Team',
            section: 0,
            leaves: (uid) => [
              ['employee_id.parent_id.user_id', '=', uid],
            ],
          ),
      ],
    ];

    if (_usesReports(odooMajor)) {
      return [
        ...common,
        ExpenseFilter(
          id: 'no_report',
          label: 'To Report',
          section: 1,
          leaves: (_) => [
            ['sheet_id', '=', false],
          ],
        ),
        ExpenseFilter(
          id: 'refused',
          label: 'Refused',
          section: 1,
          leaves: (_) => [
            ['state', '=', 'refused'],
          ],
        ),
        ExpenseFilter(
          id: 'to_submit',
          label: 'To Submit',
          section: 2,
          leaves: (uid) => [
            [
              'state',
              'in',
              ['draft', 'reported'],
            ],
            ['employee_id.user_id', '=', uid],
          ],
        ),
        ExpenseFilter(
          id: 'submitted',
          label: 'Under Validation',
          section: 2,
          leaves: (uid) => [
            ['state', '=', 'submitted'],
            ['employee_id.user_id', '=', uid],
          ],
        ),
        ExpenseFilter(
          id: 'approved',
          label: 'To be Reimbursed',
          section: 2,
          leaves: (uid) => [
            ['state', '=', 'approved'],
            ['payment_mode', '=', 'own_account'],
            ['employee_id.user_id', '=', uid],
          ],
        ),
      ];
    }

    // Odoo 20 puts "Action Required" in a separator group of its own between
    // "whose" and "paid by", which pushes the other two along by one.
    final shift = _hasActionRequired(odooMajor) ? 1 : 0;

    return [
      ...common,
      if (shift == 1)
        ExpenseFilter(
          id: 'action_required',
          label: 'Action Required',
          section: 1,
          leaves: (_) => [
            [
              'state',
              'not in',
              ['paid', 'refused'],
            ],
          ],
        ),
      ExpenseFilter(
        id: 'by_company',
        label: 'Paid by Company',
        section: 1 + shift,
        leaves: (_) => [
          ['payment_mode', '=', 'company_account'],
        ],
      ),
      ExpenseFilter(
        id: 'by_employee',
        label: 'Paid by Employee',
        section: 1 + shift,
        leaves: (_) => [
          ['payment_mode', '=', 'own_account'],
        ],
      ),
      ExpenseFilter(
        id: 'draft',
        label: 'To Submit',
        section: 2 + shift,
        leaves: (_) => [
          ['state', '=', 'draft'],
        ],
      ),
      ExpenseFilter(
        id: 'submitted',
        label: 'Waiting Approval',
        section: 2 + shift,
        leaves: (_) => [
          ['state', '=', 'submitted'],
        ],
      ),
      ExpenseFilter(
        id: 'approved',
        label: 'To Post',
        section: 2 + shift,
        leaves: (_) => [
          ['state', '=', 'approved'],
        ],
      ),
      ExpenseFilter(
        id: 'to_pay',
        label: 'Waiting Reimbursement',
        section: 2 + shift,
        leaves: (_) => [
          ['state', '=', 'approved'],
          ['payment_mode', '=', 'own_account'],
        ],
      ),
    ];
  }

  /// The group-by options.
  ///
  /// `department_id` lives on `hr.expense` only from Odoo 19, which is why 17
  /// and 18 do not offer it. Grouping by employee is offered only to an
  /// administrator — everyone else's list is their own, so it would produce a
  /// single group with their name on it.
  static List<ExpenseGroupBy> groupBys({
    required int? odooMajor,
    bool isAdmin = true,
  }) => [
    if (isAdmin)
      const ExpenseGroupBy(
        field: 'employee_id',
        label: 'Employee',
        description: 'Group expenses by who filed them',
      ),
    const ExpenseGroupBy(
      field: 'product_id',
      label: 'Category',
      description: 'Group expenses by expense category',
    ),
    const ExpenseGroupBy(
      field: 'state',
      label: 'Status',
      description: 'Group expenses by where they are in the flow',
    ),
    if (_hasActionRequired(odooMajor))
      const ExpenseGroupBy(
        field: 'payment_mode',
        label: 'Reimbursement',
        description: 'Group expenses by who paid for them',
      ),
    const ExpenseGroupBy(
      field: 'date',
      label: 'Expense Date',
      description: 'Group expenses by the month they were spent',
    ),
    const ExpenseGroupBy(
      field: 'company_id',
      label: 'Company',
      description: 'Group expenses by company',
    ),
    if (!_usesReports(odooMajor))
      const ExpenseGroupBy(
        field: 'department_id',
        label: 'Department',
        description: 'Group expenses by department',
      ),
  ];

  /// Builds the Odoo domain for everything the user picked.
  ///
  /// Sections are AND-ed and the filters inside one are OR-ed, which is what
  /// the search view means by its separators. The date range is a plain extra
  /// condition, AND-ed on top.
  static List<dynamic> buildDomain({
    required Iterable<String> selectedFilterIds,
    required int uid,
    required int? odooMajor,
    required bool isApprover,
    bool isAdmin = true,
    String? dateFrom,
    String? dateTo,
  }) {
    final domain = <dynamic>[];
    final selected = selectedFilterIds.toSet();
    // Only filters this user is actually offered can contribute, so a stale
    // selection cannot survive a change of role.
    final available = filters(
      odooMajor: odooMajor,
      isApprover: isApprover,
      isAdmin: isAdmin,
    );

    final bySection = <int, List<ExpenseFilter>>{};
    for (final filter in available.where((f) => selected.contains(f.id))) {
      bySection.putIfAbsent(filter.section, () => []).add(filter);
    }

    final sections = bySection.keys.toList()..sort();
    for (final section in sections) {
      final chosen = bySection[section]!;
      if (chosen.length == 1) {
        // On its own a filter needs no bracketing: leaves sitting next to each
        // other are already AND-ed, which is how Odoo writes these domains.
        domain.addAll(chosen.first.leaves(uid));
        continue;
      }
      // As one operand of an OR it does, hence the explicit '&'.
      final operands = chosen.map((f) => _and(f.leaves(uid))).toList();
      domain.addAll(_or(operands));
    }

    if (dateFrom != null && dateFrom.isNotEmpty) {
      domain.add(['date', '>=', dateFrom]);
    }
    if (dateTo != null && dateTo.isNotEmpty) {
      domain.add(['date', '<=', dateTo]);
    }

    return domain;
  }

  /// `[A, B]` → `['&', A, B]`, which makes a multi-leaf condition usable as a
  /// single operand.
  static List<dynamic> _and(List<List<dynamic>> leaves) {
    if (leaves.length == 1) return [leaves.first];
    return [for (var i = 0; i < leaves.length - 1; i++) '&', ...leaves];
  }

  /// `[A, B, C]` → `['|', '|', A, B, C]`. `|` is binary, so N operands need
  /// N-1 of them in front.
  static List<dynamic> _or(List<List<dynamic>> operands) {
    if (operands.isEmpty) return const [];
    if (operands.length == 1) return operands.first;
    return [
      for (var i = 0; i < operands.length - 1; i++) '|',
      ...operands.expand((operand) => operand),
    ];
  }
}
