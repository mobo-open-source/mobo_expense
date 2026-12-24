import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/services/expense_services.dart';

/// Field names verified against `addons/hr_expense/models/hr_expense.py` in
/// each version's own source.
void main() {
  group('expense fields per Odoo version', () {
    final odoo19 = ExpenseServices.expenseFields(isOdoo19OrLater: true);
    final odoo18 = ExpenseServices.expenseFields(isOdoo19OrLater: false);

    test('the fields every version has are asked for on both', () {
      for (final field in [
        'employee_id',
        'name',
        'date',
        'product_id',
        'payment_mode',
        'company_id',
        'total_amount',
        'tax_amount',
        'state',
      ]) {
        expect(odoo19, contains(field), reason: field);
        expect(odoo18, contains(field), reason: field);
      }
    });

    test('19-only fields are never asked of a 17 or 18 server', () {
      // Naming one of these on 17/18 fails the whole read, which showed up as
      // an empty list rather than as an error.
      for (final field in [
        'department_id',
        'manager_id',
        'split_expense_origin_id',
        'untaxed_amount',
      ]) {
        expect(odoo19, contains(field), reason: field);
        expect(odoo18, isNot(contains(field)), reason: field);
      }
    });

    test('the report link is asked for only where the report exists', () {
      // hr.expense.sheet was merged into hr.expense in 19.
      expect(odoo18, contains('sheet_id'));
      expect(odoo19, isNot(contains('sheet_id')));
    });

    test('the untaxed amount is named per version', () {
      expect(odoo19, contains('untaxed_amount'));
      expect(odoo18, contains('untaxed_amount_currency'));
    });
  });

  group('Expense.fromJson', () {
    Map<String, dynamic> row(Map<String, dynamic> extra) => {
      'id': 1,
      'name': 'Lunch',
      'date': '2026-01-15',
      'total_amount': 120.0,
      'state': 'draft',
      ...extra,
    };

    test('reads the untaxed amount under either version\'s name', () {
      expect(Expense.fromJson(row({'untaxed_amount': 100.0})).untaxAmount, 100);
      expect(
        Expense.fromJson(row({'untaxed_amount_currency': 90.0})).untaxAmount,
        90,
      );
    });

    test('an absent untaxed amount is zero, not a crash', () {
      expect(Expense.fromJson(row({})).untaxAmount, 0);
    });

    test('survives a row missing the fields its version does not have', () {
      // A 17/18 row carries no department, manager or split origin.
      final expense = Expense.fromJson(
        row({
          'sheet_id': [4, 'EXP/001'],
        }),
      );
      expect(expense.department, isEmpty);
      expect(expense.manager, isEmpty);
      expect(expense.splitExpense, isEmpty);
      expect(expense.name, 'Lunch');
    });

    test(
      'a draft with no name or product, as Odoo 20 allows, still parses',
      () {
        // Odoo 20 dropped `required` from `name`, and a draft created from an
        // attached receipt has neither it nor a product. An empty Char reads as
        // `false`, which used to fail the whole list it was in.
        final expense = Expense.fromJson(
          row({
            'name': false,
            'product_id': false,
            'description': false,
            'payment_mode': false,
          }),
        );
        expect(expense.name, '');
        expect(expense.productId, isEmpty);
        expect(expense.description, '');
        expect(expense.paymentMode, '');
      },
    );
  });
}
