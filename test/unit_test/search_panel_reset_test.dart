import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mobo_expenses/model/expense_group.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';

import '../mocks/mock.dart';

/// Switching, adding or signing out of an account resets the providers. The
/// search panel has to go with them: the previous account's filters are not
/// the next one's, and a grouping computed for one user's records means
/// nothing for another's.
void main() {
  test('resetting clears every part of the search panel', () {
    final provider = CommonProvider(commonServices: MockCommonServices());

    provider.selectedFilterIds = {'my_expenses', 'draft'};
    provider.selectedCategoryList = {ExpenseCategory(id: 1, name: 'Food')};
    provider.fromDateController.text = '01-01-2026';
    provider.toDateController.text = '31-01-2026';
    provider.domain = [
      ['state', '=', 'draft'],
    ];

    // Two filters plus both ends of the date range; categories are no longer
    // part of the panel.
    expect(provider.activeFilterCount, 4);

    provider.reset();

    expect(provider.selectedFilterIds, isEmpty);
    expect(provider.selectedCategoryList, isEmpty);
    expect(provider.fromDateController.text, isEmpty);
    expect(provider.toDateController.text, isEmpty);
    expect(provider.domain, isEmpty);
    expect(provider.activeFilterCount, 0);
  });

  test('resetting clears the grouping and the groups it loaded', () {
    final provider = ExpenseProvider(services: MockServices());

    provider.setGroupBy('employee_id');
    provider.groups = const [
      ExpenseGroup(
        key: '4',
        label: 'Marc Demo',
        count: 3,
        total: 120,
        domain: [],
      ),
    ];
    provider.groupRecords['4'] = const [];
    provider.loadingGroups.add('4');

    expect(provider.isGrouped, isTrue);

    provider.reset();

    expect(provider.isGrouped, isFalse);
    expect(provider.groupByField, isNull);
    expect(provider.groups, isEmpty);
    expect(provider.groupRecords, isEmpty);
    expect(provider.loadingGroups, isEmpty);
  });
}
