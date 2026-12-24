import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mobo_expenses/model/expense_attachment_model.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/model/tax_model.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/services/expense_services.dart';
import 'package:mocktail/mocktail.dart';

import '../mocks/mock.dart';

Expense _expense({
  List<dynamic> attachment = const [],
  List<dynamic>? product,
}) {
  return Expense(
    id: 1,
    employeeId: const [1, 'Ann'],
    taxIds: const [],
    name: 'Lunch',
    date: '13-06-2025',
    productId: product ?? const [3, 'Meals'],
    paymentMode: 'own_account',
    activityIds: const [],
    companyId: const [1, 'Acme'],
    totalAmount: 100,
    taxAmount: 0,
    untaxAmount: 100,
    state: 'draft',
    description: '',
    department: const [],
    manager: const [],
    attachment: attachment,
    splitExpense: const [],
  );
}

void main() {
  late ExpenseProvider provider;
  late CommonProvider common;
  late MockServices services;

  setUpAll(() {
    registerFallbackValue(FakeExpense());
    registerFallbackValue(FakeExpenseAttachment());
  });

  setUp(() {
    services = MockServices();
    provider = ExpenseProvider(services: services);
    common = CommonProvider(commonServices: MockCommonServices());
    when(() => services.updateExpense(any())).thenAnswer((_) async => true);
    when(
      () => services.deleteExpenseAttachment(any()),
    ).thenAnswer((_) async {});
  });

  group('updating an expense', () {
    test('writes the record even when it already has a receipt', () async {
      // The receipt is on the expense (`message_main_attachment_id`) and the
      // user did not touch it. This used to skip the write and still say true.
      final ok = await provider.updateExpense(
        _expense(attachment: [5, 'r.png']),
      );

      expect(ok, isTrue);
      verify(() => services.updateExpense(any())).called(1);
      verifyNever(() => services.deleteExpenseAttachment(any()));
    });

    test(
      'a receipt the user removed is deleted by the id read for it',
      () async {
        provider.attachmentId = 5;
        provider.deleteAttachment();

        await provider.updateExpense(_expense(attachment: [5, 'r.png']));

        verify(() => services.updateExpense(any())).called(1);
        verify(() => services.deleteExpenseAttachment(5)).called(1);
      },
    );

    test('nothing is deleted when no id was read for this expense', () async {
      // The previous expense's id used to survive in `attachmentId`.
      provider.attachmentId = null;
      provider.isDeleted = true;

      await provider.updateExpense(_expense());

      verifyNever(() => services.deleteExpenseAttachment(any()));
    });

    test(
      'a failed write reports false and does not delete the receipt',
      () async {
        when(
          () => services.updateExpense(any()),
        ).thenThrow(Exception('server'));
        provider.attachmentId = 5;
        provider.isDeleted = true;

        expect(await provider.updateExpense(_expense()), isFalse);
        verifyNever(() => services.deleteExpenseAttachment(any()));
      },
    );

    test('the changed flags are cleared once the attempt is over', () async {
      provider.isAttachmentChanged = true;
      provider.isDeleted = true;
      when(() => services.updateExpense(any())).thenThrow(Exception('server'));

      await provider.updateExpense(_expense());

      expect(provider.isAttachmentChanged, isFalse);
      expect(provider.isDeleted, isFalse);
    });
  });

  group('receipt state', () {
    test('resetAttachmentState forgets a receipt left by another form', () {
      provider
        ..attachment = ExpenseAttachmentModel(id: 5, name: 'a', datas: 'x')
        ..attachmentId = 5
        ..isAttachmentChanged = true
        ..isDeleted = true;

      provider.resetAttachmentState();

      expect(provider.attachment, isNull);
      expect(provider.attachmentId, isNull);
      expect(provider.isAttachmentChanged, isFalse);
      expect(provider.isDeleted, isFalse);
    });

    test(
      'an expense with no receipt does not keep the previous one\'s id',
      () async {
        provider.attachmentId = 10;
        when(
          () => services.getAttachmentOfExpense(any()),
        ).thenAnswer((_) async => null);

        await provider.getExpenseAttachment(2);

        expect(provider.attachment, isNull);
        expect(provider.attachmentId, isNull);
      },
    );
  });

  group('creating an expense', () {
    Future<bool> submit() => provider.submitExpense(
      employeeId: 1,
      name: 'Lunch',
      amount: 10,
      taxId: const [],
      date: '13-06-2025',
      categoryId: 3,
      paymentBy: 'own_account',
      attachment: ExpenseAttachmentModel(id: 0, name: 'a', datas: 'x'),
    );

    void stubAdd(Future<bool> Function() answer) {
      when(
        () => services.addExpense(
          attachment: any(named: 'attachment'),
          employeeId: any(named: 'employeeId'),
          name: any(named: 'name'),
          amount: any(named: 'amount'),
          taxId: any(named: 'taxId'),
          date: any(named: 'date'),
          categoryId: any(named: 'categoryId'),
          paymentBy: any(named: 'paymentBy'),
          notes: any(named: 'notes'),
        ),
      ).thenAnswer((_) => answer());
    }

    test(
      'an expense whose receipt failed to attach still counts as created',
      () async {
        // Reporting this as a failure sent the user back to press Create again,
        // which made a second expense.
        stubAdd(() async => throw const ExpenseAttachmentUploadException(7));

        expect(await submit(), isTrue);
        expect(provider.lastSubmitAttachmentFailed, isTrue);
      },
    );

    test('the receipt flag does not carry over to the next attempt', () async {
      stubAdd(() async => throw const ExpenseAttachmentUploadException(7));
      await submit();

      stubAdd(() async => true);
      expect(await submit(), isTrue);
      expect(provider.lastSubmitAttachmentFailed, isFalse);
    });

    test('a failure to create is still a failure', () async {
      stubAdd(() async => false);
      expect(await submit(), isFalse);
      expect(provider.lastSubmitAttachmentFailed, isFalse);
    });

    test(
      'a description of only spaces is refused before the server is asked',
      () async {
        final ok = await provider.submitExpense(
          employeeId: 1,
          name: '   ',
          amount: 10,
          taxId: const [],
          date: '13-06-2025',
          categoryId: 3,
          paymentBy: 'own_account',
        );

        expect(ok, isFalse);
        verifyNever(
          () => services.addExpense(
            attachment: any(named: 'attachment'),
            employeeId: any(named: 'employeeId'),
            name: any(named: 'name'),
            amount: any(named: 'amount'),
            taxId: any(named: 'taxId'),
            date: any(named: 'date'),
            categoryId: any(named: 'categoryId'),
            paymentBy: any(named: 'paymentBy'),
            notes: any(named: 'notes'),
          ),
        );
      },
    );
  });

  group('the create form is ready only when it can be sent', () {
    setUp(() {
      common.selctedEmployee = Employee(id: 1, name: 'Ann', workPhone: '1');
      common.selectedCategory = ExpenseCategory(id: 3, name: 'Meals');
    });

    bool ready({
      String title = 'Taxi',
      String amount = '100',
      String date = '13-06-2025',
    }) => common.isFormReady(title: title, amount: amount, date: date);

    test(
      'is ready when everything is filled in',
      () => expect(ready(), isTrue),
    );
    test(
      'accepts a comma decimal',
      () => expect(ready(amount: '12,5'), isTrue),
    );
    test(
      'is not ready for a description of only spaces',
      () => expect(ready(title: '  '), isFalse),
    );
    test(
      'is not ready for an amount that is not a number',
      () => expect(ready(amount: 'abc'), isFalse),
    );
    test(
      'is not ready for an amount of zero',
      () => expect(ready(amount: '0'), isFalse),
    );
    test(
      'is not ready for a negative amount',
      () => expect(ready(amount: '-1'), isFalse),
    );
    test('is not ready without a category', () {
      common.selectedCategory = null;
      expect(ready(), isFalse);
    });
    test('is not ready without an employee', () {
      common.selctedEmployee = null;
      expect(ready(), isFalse);
    });
  });

  group('opening the edit form', () {
    test(
      'a category missing from the list leaves it unselected instead of throwing',
      () {
        common.categoryList = [ExpenseCategory(id: 1, name: 'Other')];

        expect(() => common.initial(_expense()), returnsNormally);
        expect(common.selectedCategory, isNull);
      },
    );

    test(
      'taxes the company does not offer are skipped instead of throwing',
      () {
        common.totalTax = [
          TaxModel(id: 1, name: 'A'),
          TaxModel(id: 2, name: 'B'),
        ];

        common.initialTax([1, 99]);

        expect(common.selectedTax.map((t) => t.id), [1]);
      },
    );
  });
}
