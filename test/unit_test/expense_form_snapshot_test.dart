import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/utils/amount.dart';
import 'package:mobo_expenses/features/home/edit_expense/expense_form_snapshot.dart';
import 'package:mobo_expenses/model/expense_attachment_model.dart';

ExpenseFormSnapshot _form({
  int? employeeId = 1,
  String description = 'Lunch',
  String date = '13-06-2025',
  int? categoryId = 3,
  String paidBy = 'own_account',
  String amount = '100.0',
  List<int> taxIds = const [1, 2],
  String note = '',
  ExpenseAttachmentModel? attachment,
}) => ExpenseFormSnapshot.of(
  employeeId: employeeId,
  description: description,
  date: date,
  categoryId: categoryId,
  paidBy: paidBy,
  amountText: amount,
  taxIds: taxIds,
  note: note,
  attachment: attachment,
);

void main() {
  group('what counts as an edit', () {
    test('the same form is not an edit', () {
      expect(_form(), _form());
    });

    test('surrounding spaces, 100 vs 100.0 and tax order are not edits', () {
      expect(
        _form(description: '  Lunch ', amount: '100', taxIds: [2, 1]),
        _form(),
      );
    });

    test('a comma decimal reads as the same number', () {
      expect(_form(amount: '12,5'), _form(amount: '12.5'));
    });

    for (final change in <String, ExpenseFormSnapshot>{
      'description': _form(description: 'Dinner'),
      'amount': _form(amount: '101'),
      'date': _form(date: '14-06-2025'),
      'category': _form(categoryId: 4),
      'employee': _form(employeeId: 2),
      'paid by': _form(paidBy: 'company_account'),
      'taxes': _form(taxIds: [1]),
      'note': _form(note: 'client'),
    }.entries) {
      test('a different ${change.key} is an edit', () {
        expect(change.value, isNot(_form()));
      });
    }

    test('a receipt picked from the device is an edit', () {
      final loaded = ExpenseAttachmentModel(id: 9, name: 'a.png', datas: 'abc');
      final picked = ExpenseAttachmentModel(id: 0, name: 'a.png', datas: 'abc');

      expect(_form(attachment: loaded), _form(attachment: loaded));
      expect(_form(attachment: picked), isNot(_form(attachment: loaded)));
    });

    test('removing the receipt is an edit', () {
      final loaded = ExpenseAttachmentModel(id: 9, name: 'a.png', datas: 'abc');
      expect(_form(attachment: null), isNot(_form(attachment: loaded)));
    });

    test('the loaded parts fill in without making the form look edited', () {
      final loaded = ExpenseAttachmentModel(id: 9, name: 'a.png', datas: 'abc');
      final opened = _form(taxIds: const [], attachment: null);

      expect(
        opened.withLoaded(taxIds: [2, 1], attachment: loaded),
        _form(taxIds: [1, 2], attachment: loaded),
      );
    });
  });

  group('what counts as complete', () {
    test('a filled form is complete', () {
      expect(_form().isComplete, isTrue);
    });

    for (final missing in <String, ExpenseFormSnapshot>{
      'employee': _form(employeeId: null),
      'description': _form(description: ''),
      'a description of only spaces': _form(description: '   '),
      'date': _form(date: ''),
      'category': _form(categoryId: null),
      'amount': _form(amount: ''),
      'a non-numeric amount': _form(amount: 'abc'),
      'an amount of zero': _form(amount: '0'),
      'a negative amount': _form(amount: '-5'),
      'paid by': _form(paidBy: ''),
    }.entries) {
      test('a form without ${missing.key} is not complete', () {
        expect(missing.value.isComplete, isFalse);
      });
    }

    test('taxes and notes are optional', () {
      expect(_form(taxIds: const [], note: '').isComplete, isTrue);
    });
  });

  group('parseAmount', () {
    test('reads dot and comma decimals', () {
      expect(parseAmount('12.5'), 12.5);
      expect(parseAmount(' 12,5 '), 12.5);
    });

    test('rejects what is not a number', () {
      for (final text in ['', '  ', 'abc', '1.2.3', 'NaN', 'Infinity', null]) {
        expect(parseAmount(text), isNull, reason: '"$text"');
      }
    });
  });
}
