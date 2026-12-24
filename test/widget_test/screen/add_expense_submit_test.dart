import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/add_expense/add_expenses_screen.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mock.dart';
import '../helpers/test_wrapper.dart';
import '../mocks/mock_provider.dart';

void main() {
  late MockExpenseProvider expenseProvider;
  late MockCommonProvider commonProvider;
  late MockUserProvider userProvider;

  setUp(() {
    expenseProvider = MockExpenseProvider();
    commonProvider = MockCommonProvider();
    userProvider = MockUserProvider();
    registerFallbackValue(FakeBuildContext());
    registerFallbackValue(FakeExpenseAttachment());

    final meals = ExpenseCategory(id: 1, name: 'Meals');

    when(() => commonProvider.isShow).thenReturn(false);
    when(() => commonProvider.isLoading).thenReturn(false);
    when(() => commonProvider.categoryShow).thenReturn(false);
    when(
      () => commonProvider.employeeController,
    ).thenReturn(TextEditingController());
    when(
      () => commonProvider.paidBy,
    ).thenReturn(TextEditingController(text: 'company_account'));
    when(() => commonProvider.employeeList).thenReturn([]);
    when(() => commonProvider.categoryList).thenReturn([meals]);
    when(() => commonProvider.selectedCategory).thenReturn(meals);
    when(() => commonProvider.selectedTax).thenReturn([]);
    when(() => commonProvider.totalTax).thenReturn([]);
    when(() => commonProvider.taxAmount).thenReturn(0.0);
    when(
      () => commonProvider.selctedEmployee,
    ).thenReturn(Employee(id: 1, name: 'fake', workPhone: '1'));
    when(
      () => commonProvider.currentExpenseEmployee(),
    ).thenAnswer((_) async {});
    when(() => commonProvider.disposeInTax()).thenReturn(null);
    when(() => commonProvider.getFullTax()).thenAnswer((_) async {});
    when(
      () => commonProvider.isFormReady(
        amount: any(named: 'amount'),
        date: any(named: 'date'),
        title: any(named: 'title'),
      ),
    ).thenReturn(true);

    when(() => expenseProvider.isLoading).thenReturn(false);
    when(() => expenseProvider.isInitialLoading).thenReturn(false);
    when(() => expenseProvider.odooVersion).thenReturn('19');
    when(() => expenseProvider.expenseInitial()).thenReturn(null);

    when(() => userProvider.isAdmin).thenReturn(true);
  });

  void stubSubmit(Future<bool> Function() answer) {
    when(
      () => expenseProvider.submitExpense(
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

  void verifySubmitted(int times) {
    Future<bool> call() => expenseProvider.submitExpense(
      attachment: any(named: 'attachment'),
      employeeId: any(named: 'employeeId'),
      name: any(named: 'name'),
      amount: any(named: 'amount'),
      taxId: any(named: 'taxId'),
      date: any(named: 'date'),
      categoryId: any(named: 'categoryId'),
      paymentBy: any(named: 'paymentBy'),
      notes: any(named: 'notes'),
    );
    if (times == 0) {
      verifyNever(call);
    } else {
      verify(call).called(times);
    }
  }

  Future<void> pumpCreate(WidgetTester tester, {String amount = '150'}) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: const AddExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    await tester.pump();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), 'Lunch');
    await tester.enterText(fields.at(2), amount);
    await tester.pump();
  }

  Finder createButton() => find.byKey(const Key('button_container'));

  Future<void> tapCreate(WidgetTester tester) async {
    await tester.ensureVisible(createButton());
    await tester.tap(createButton());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets(
    'goes straight to the loading dialog, with no question first, and reports '
    'a failure',
    (tester) async {
      final gate = Completer<bool>();
      stubSubmit(() => gate.future);

      await pumpCreate(tester);
      await tapCreate(tester);

      // Tapping Create is the decision: nothing asks "are you sure?".
      expect(find.text('Add Expense?'), findsNothing);
      expect(find.text('Adding Expense...'), findsOneWidget);
      verifySubmitted(1);

      gate.complete(false);
      await settle(tester);

      expect(find.text('Adding Expense...'), findsNothing);
      expect(
        find.text('Could not add the expense. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Create Expense'), findsWidgets);
    },
  );

  testWidgets('an exception takes the loading dialog down and is reported', (
    tester,
  ) async {
    stubSubmit(() async => throw Exception('connection reset'));

    await pumpCreate(tester);
    await tapCreate(tester);
    await settle(tester);

    expect(find.text('Adding Expense...'), findsNothing);
    expect(
      find.text('Could not add the expense. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('can be tried again after a failure', (tester) async {
    stubSubmit(() async => false);

    await pumpCreate(tester);
    await tapCreate(tester);
    await settle(tester);
    expect(find.text('Adding Expense...'), findsNothing);

    // The error snackbar floats over the button until it times out.
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 500));

    await tapCreate(tester);
    await settle(tester);

    verifySubmitted(2);
    expect(find.text('Adding Expense...'), findsNothing);
  });

  testWidgets('two quick taps send once', (tester) async {
    final gate = Completer<bool>();
    stubSubmit(() => gate.future);

    await pumpCreate(tester);
    await tester.ensureVisible(createButton());
    final onPressed = tester.widget<TextButton>(createButton()).onPressed!;
    // Both land before the loading dialog's route is up — with no question in
    // between, nothing but the guard stands in the way of a second expense.
    onPressed();
    onPressed();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    verifySubmitted(1);
    expect(find.text('Adding Expense...'), findsOneWidget);

    gate.complete(false);
    await settle(tester);
  });

  testWidgets('a third tap while it is still sending is ignored too', (
    tester,
  ) async {
    final gate = Completer<bool>();
    stubSubmit(() => gate.future);

    await pumpCreate(tester);
    await tester.ensureVisible(createButton());
    final onPressed = tester.widget<TextButton>(createButton()).onPressed!;
    onPressed();
    await tester.pump(const Duration(milliseconds: 400));

    onPressed();
    onPressed();
    await tester.pump();

    verifySubmitted(1);

    gate.complete(false);
    await settle(tester);
  });

  testWidgets(
    'an amount that is not a number is refused before anything is sent',
    (tester) async {
      stubSubmit(() async => true);

      await pumpCreate(tester, amount: 'abc');
      await tapCreate(tester);

      expect(find.text('Adding Expense...'), findsNothing);
      expect(find.text('Please check the required field'), findsOneWidget);
      verifySubmitted(0);
    },
  );

  testWidgets('sends what was typed, trimmed, with the amount as a number', (
    tester,
  ) async {
    double? sentAmount;
    String? sentName;
    when(
      () => expenseProvider.submitExpense(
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
    ).thenAnswer((invocation) async {
      sentAmount = invocation.namedArguments[#amount] as double;
      sentName = invocation.namedArguments[#name] as String;
      return false;
    });

    await pumpCreate(tester, amount: '12,5');
    await tapCreate(tester);
    await settle(tester);

    // `double.parse('12,5')` threw here.
    expect(sentAmount, 12.5);
    expect(sentName, 'Lunch');
  });

  testWidgets('the create button is off while the form is not ready', (
    tester,
  ) async {
    when(
      () => commonProvider.isFormReady(
        amount: any(named: 'amount'),
        date: any(named: 'date'),
        title: any(named: 'title'),
      ),
    ).thenReturn(false);

    await pumpCreate(tester);

    expect(tester.widget<TextButton>(createButton()).onPressed, isNull);
  });
}
