import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mobo_expenses/model/montly_expense_model.dart';
import 'package:mobo_expenses/provider/common_provider.dart';

import '../mocks/mock.dart';

/// Every report tab fetches only when its own list is empty, so emptying them
/// is what makes a change to an expense show up there.
void main() {
  test('invalidating drops every cached report', () {
    final provider = CommonProvider(commonServices: MockCommonServices());

    provider.monthlyExpenseList = [
      MonthlyAmountModel(month: 'January 2026', amount: 100),
    ];
    provider.paidExpenseList = [
      MonthlyAmountModel(month: 'January 2026', amount: 50),
    ];
    provider.categoryReportList = [
      {
        'product_id': [1, 'Food'],
        'total_amount': 100,
      },
    ];
    provider.companyMonthlyExpense = [
      MonthlyAmountModel(month: 'January 2026', amount: 900),
    ];
    provider.companyCategoryReportList = [
      {
        'product_id': [1, 'Food'],
        'total_amount': 900,
      },
    ];
    provider.companyDepartmentList = [
      {
        'department_id': [1, 'Sales'],
        'total_amount': 900,
      },
    ];
    provider.employeesReportLis = [
      {
        'employee_id': [1, 'Marc'],
        'total_amount': 900,
      },
    ];

    provider.invalidateReports();

    expect(provider.monthlyExpenseList, isEmpty);
    expect(provider.paidExpenseList, isEmpty);
    expect(provider.categoryReportList, isEmpty);
    expect(provider.companyMonthlyExpense, isEmpty);
    expect(provider.companyCategoryReportList, isEmpty);
    expect(provider.companyDepartmentList, isEmpty);
    expect(provider.employeesReportLis, isEmpty);
  });

  test('invalidating leaves the search panel alone', () {
    // An edit must not clear what the user is filtering by.
    final provider = CommonProvider(commonServices: MockCommonServices());
    provider.selectedFilterIds = {'draft'};
    provider.selectedCategoryList = {ExpenseCategory(id: 1, name: 'Food')};
    provider.domain = [
      ['state', '=', 'draft'],
    ];

    provider.invalidateReports();

    expect(provider.selectedFilterIds, {'draft'});
    expect(provider.domain, isNotEmpty);
  });
}
