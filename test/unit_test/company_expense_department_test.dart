import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/model/company_expense_model.dart';
import 'package:mobo_expenses/services/expense_services.dart';

/// Odoo 17/18: the department comes from the expense's employee.
void main() {
  CompanyExpenseModel expense(int id, Object employee) =>
      CompanyExpenseModel.fromJson({
        'id': id,
        'total_amount': 10,
        'state': 'approved',
        'employee_id': employee,
      });

  const departments = {
    7: {'id': 3, 'name': 'Sales'},
    // Keyed like an expense id below, to catch a lookup by the wrong one.
    41: {'id': 9, 'name': 'Wrong'},
  };

  test('the department is looked up by employee, not by expense', () {
    final result = ExpenseServices.withDepartments([
      expense(41, [7, 'Jane']),
    ], departments).single;

    expect(result.id, 41);
    expect(result.employeeId, 7);
    expect(result.departmentId, 3);
    expect(result.departmentName, 'Sales');
  });

  test('an expense with no employee has no department', () {
    final result = ExpenseServices.withDepartments([
      expense(41, false),
    ], departments).single;

    expect(result.employeeId, 0);
    expect(result.departmentId, 0);
  });
}
