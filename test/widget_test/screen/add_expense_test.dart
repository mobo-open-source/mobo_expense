import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/add_expense/add_expenses_screen.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mocktail/mocktail.dart';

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
    when(() => commonProvider.categoryList).thenReturn([]);
    when(() => commonProvider.selectedTax).thenReturn([]);
    when(() => commonProvider.totalTax).thenReturn([]);
    when(() => commonProvider.taxAmount).thenReturn(0.0);

    when(
      () => commonProvider.currentExpenseEmployee(),
    ).thenAnswer((_) async {});

    when(() => commonProvider.disposeInTax()).thenReturn(null);

    when(() => commonProvider.getFullTax()).thenAnswer((_) async {});
    when(() => expenseProvider.isLoading).thenReturn(false);
    when(() => expenseProvider.isInitialLoading).thenReturn(false);
    when(() => expenseProvider.odooVersion).thenReturn('19');
    when(() => expenseProvider.expenseInitial()).thenReturn(null);
    when(() => userProvider.isAdmin).thenReturn(true);
    when(
      () => commonProvider.isFormReady(
        amount: any(named: 'amount'),
        date: any(named: 'date'),
        title: any(named: 'title'),
      ),
    ).thenReturn(false);
    when(() => commonProvider.selctedEmployee).thenReturn(null);
  });

  testWidgets("Add Expense screen loads", (WidgetTester tester) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: const AddExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();
    expect(find.byType(AddExpensesScreen), findsOneWidget);
  });

  testWidgets("Add Expense screen cheking", (WidgetTester tester) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: const AddExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();
    expect(find.byType(AddExpensesScreen), findsOneWidget);
    expect(find.text("Create Expense"), findsNWidgets(2));
    expect(find.text("Employee Details"), findsWidgets);
    expect(find.text("Expense Details"), findsOneWidget);
  });

  testWidgets("checking the employee by adding ", (WidgetTester tester) async {
    final employee = Employee(id: 1, name: 'fake', workPhone: '2232');

    when(() => commonProvider.selctedEmployee).thenReturn(employee);

    await tester.pumpWidget(
      wrapWithProviders(
        child: const AddExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();
    expect(find.byType(AddExpensesScreen), findsOneWidget);
    expect(find.text("Create Expense"), findsWidgets);
    expect(find.text("Employee Details"), findsWidgets);
    expect(find.text("Expense Details"), findsOneWidget);
    expect(find.text("fake"), findsOneWidget);

    // An admin can still change the employee: the field stays the open,
    // searchable one — not a locked display — even once a value is chosen.
    // There is no separate "remove" step any more; tapping the field and
    // picking someone else replaces the value in one action instead of two.
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets("checking the adding expense selected employee not", (
    WidgetTester tester,
  ) async {
    final expenseCategory = ExpenseCategory(id: 1, name: "fakecategory");
    when(() => commonProvider.selctedEmployee).thenReturn(null);
    when(() => commonProvider.selctedEmployee).thenReturn(null);
    when(() => commonProvider.selectedCategory).thenReturn(expenseCategory);
    await tester.pumpWidget(
      wrapWithProviders(
        child: const AddExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();
    expect(find.byType(AddExpensesScreen), findsOneWidget);
    expect(find.text("Create Expense"), findsWidgets);
    expect(find.text("Employee Details"), findsWidgets);
    expect(find.text("Notes (Optional)"), findsOneWidget);
    expect(find.text("Search employees"), findsOneWidget);
  });

  testWidgets("checking the adding expense selected ", (
    WidgetTester tester,
  ) async {
    final employee = Employee(id: 1, name: 'fake', workPhone: '2232');
    final expenseCategory = ExpenseCategory(id: 1, name: "fakecategory");

    when(() => commonProvider.selctedEmployee).thenReturn(employee);
    when(() => commonProvider.selectedCategory).thenReturn(expenseCategory);
    await tester.pumpWidget(
      wrapWithProviders(
        child: const AddExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();
    expect(find.byType(AddExpensesScreen), findsOneWidget);
    expect(find.text("Create Expense"), findsWidgets);
    expect(find.text("Employee Details"), findsWidgets);
    expect(find.text("Expense Details"), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);
    expect(find.text("Enter Expense Title"), findsOneWidget);
    expect(find.text("Expense Amount"), findsOneWidget);
    // Index 0 is the employee field's own in-field search box, now that
    // its search box is the field itself rather than a separate one below.
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), 'Lunch');
    await tester.enterText(fields.at(2), '150');
    await tester.enterText(fields.at(3), '13-06-2025');
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('150'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text("Notes (Optional)"), findsOneWidget);
    expect(find.text("fake"), findsOneWidget);
    final submitButton = find.byKey(Key("button_container"));
    expect(submitButton, findsOneWidget);
  });

  testWidgets("a non-admin cannot change the auto-selected employee", (
    WidgetTester tester,
  ) async {
    final employee = Employee(id: 1, name: 'fake', workPhone: '2232');

    when(() => userProvider.isAdmin).thenReturn(false);
    when(() => commonProvider.selctedEmployee).thenReturn(employee);

    await tester.pumpWidget(
      wrapWithProviders(
        child: const AddExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();

    // The employee is still shown …
    expect(find.text("fake"), findsOneWidget);

    // … but as plain, non-editable text: a non-admin gets no in-field
    // search box for it at all, only Title/Amount/Date/Notes' four.
    expect(find.byType(TextField), findsNWidgets(4));
  });

  testWidgets("an admin can still change the auto-selected employee", (
    WidgetTester tester,
  ) async {
    final employee = Employee(id: 1, name: 'fake', workPhone: '2232');

    when(() => userProvider.isAdmin).thenReturn(true);
    when(() => commonProvider.selctedEmployee).thenReturn(employee);

    await tester.pumpWidget(
      wrapWithProviders(
        child: const AddExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();

    expect(find.text("fake"), findsOneWidget);

    // An admin's employee field is a fifth, genuinely editable TextField
    // alongside Title/Amount/Date/Notes' four.
    expect(find.byType(TextField), findsNWidgets(5));
  });
}
