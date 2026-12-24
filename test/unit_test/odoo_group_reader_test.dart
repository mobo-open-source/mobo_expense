import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/services/odoo_group_reader.dart';
import 'package:mobo_expenses/core/utils/odoo_compat.dart';
import 'package:mobo_expenses/model/expense_group.dart';
import 'package:mobo_expenses/model/montly_expense_model.dart';

/// `formatted_read_group` (Odoo 19 and 20) and `read_group` (17 and 18) answer
/// in different shapes, and Odoo 20 removed the old `read_group` signature, so
/// [OdooGroupReader] translates the first into the second. The rows below are
/// what `web/models/models.py::_web_read_group_format` builds.
void main() {
  const domain = [
    ['employee_id.user_id', '=', 7],
  ];

  group('which call each release gets', () {
    test('17 and 18 use read_group', () {
      expect(const OdooCompat(17).hasFormattedReadGroup, isFalse);
      expect(const OdooCompat(18).hasFormattedReadGroup, isFalse);
    });

    test('19 and 20 use formatted_read_group', () {
      expect(const OdooCompat(19).hasFormattedReadGroup, isTrue);
      expect(const OdooCompat(20).hasFormattedReadGroup, isTrue);
    });
  });

  group('OdooGroupReader.fromFormatted', () {
    test('keeps a many2one as [id, name]', () {
      final row = OdooGroupReader.fromFormatted(
        {
          'product_id': [4, 'Travel'],
          'total_amount:sum': 120.5,
          '__count': 3,
          '__extra_domain': [
            ['product_id', '=', 4],
          ],
        },
        domain: domain,
        groupBy: ['product_id'],
        sums: ['total_amount'],
      );

      expect(row['product_id'], [4, 'Travel']);
      expect(row['total_amount'], 120.5);
      expect(row['__count'], 3);
    });

    test('reduces a month group to its label, as read_group gave it', () {
      final row = OdooGroupReader.fromFormatted(
        {
          'date:month': ['2026-09-01', 'September 2026'],
          'total_amount:sum': 80,
          '__count': 2,
          '__extra_domain': [
            ['date', '>=', '2026-09-01'],
            ['date', '<', '2026-10-01'],
          ],
        },
        domain: const [],
        groupBy: ['date:month'],
        sums: ['total_amount'],
      );

      expect(row['date:month'], 'September 2026');
      // The reports read it through the model that already expected a string.
      final model = MonthlyAmountModel.fromJson(row);
      expect(model.month, 'September 2026');
      expect(model.amount, 80.0);
    });

    test('leaves a selection group as its raw key', () {
      final row = OdooGroupReader.fromFormatted(
        {
          'state': 'submitted',
          'total_amount:sum': 10,
          '__count': 1,
          '__extra_domain': [
            ['state', '=', 'submitted'],
          ],
        },
        domain: const [],
        groupBy: ['state'],
        sums: ['total_amount'],
      );

      expect(row['state'], 'submitted');
    });

    test('the "none" group stays false, never null', () {
      final row = OdooGroupReader.fromFormatted(
        {
          'department_id': false,
          'total_amount:sum': 5,
          '__count': 1,
          '__extra_domain': [
            ['department_id', '=', false],
          ],
        },
        domain: const [],
        groupBy: ['department_id'],
        sums: ['total_amount'],
      );
      expect(row['department_id'], false);

      final nullGroup = OdooGroupReader.fromFormatted(
        {
          'date:month': null,
          'total_amount:sum': 0,
          '__count': 1,
          '__extra_domain': const [],
        },
        domain: const [],
        groupBy: ['date:month'],
        sums: ['total_amount'],
      );
      expect(nullGroup['date:month'], false);
    });

    test('an empty sum is zero, whether it arrives as null or as false', () {
      for (final empty in [null, false]) {
        final row = OdooGroupReader.fromFormatted(
          {'state': 'draft', 'total_amount:sum': empty, '__count': 1},
          domain: const [],
          groupBy: ['state'],
          sums: ['total_amount'],
        );
        expect(row['total_amount'], 0, reason: '$empty');
      }
    });

    test('__domain is the query domain plus the group, like read_group', () {
      final row = OdooGroupReader.fromFormatted(
        {
          'product_id': [4, 'Travel'],
          'total_amount:sum': 1,
          '__count': 1,
          '__extra_domain': [
            ['product_id', '=', 4],
          ],
        },
        domain: domain,
        groupBy: ['product_id'],
        sums: ['total_amount'],
      );

      expect(row['__domain'], [
        ['employee_id.user_id', '=', 7],
        ['product_id', '=', 4],
      ]);
    });
  });

  group('ExpenseGroup from a translated row', () {
    test('a many2one group is keyed by id and labelled by name', () {
      final group = ExpenseGroup.fromReadGroup(
        OdooGroupReader.fromFormatted(
          {
            'employee_id': [9, 'Mitchell Admin'],
            'total_amount:sum': 42,
            '__count': 4,
            '__extra_domain': [
              ['employee_id', '=', 9],
            ],
          },
          domain: const [],
          groupBy: ['employee_id'],
          sums: ['total_amount'],
        ),
        groupSpec: 'employee_id',
        field: 'employee_id',
      );

      expect(group.key, '9');
      expect(group.label, 'Mitchell Admin');
      expect(group.count, 4);
      expect(group.total, 42);
      expect(group.domain, [
        ['employee_id', '=', 9],
      ]);
    });

    test('Odoo 20 payment_mode groups read as who paid', () {
      ExpenseGroup of(String mode) => ExpenseGroup.fromReadGroup(
        OdooGroupReader.fromFormatted(
          {'payment_mode': mode, 'total_amount:sum': 1, '__count': 1},
          domain: const [],
          groupBy: ['payment_mode'],
          sums: ['total_amount'],
        ),
        groupSpec: 'payment_mode',
        field: 'payment_mode',
      );

      expect(of('own_account').label, 'Paid by Employee');
      expect(of('company_account').label, 'Paid by Company');
    });
  });
}
