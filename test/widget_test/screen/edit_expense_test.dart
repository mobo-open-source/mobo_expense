import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/edit_expense/edit_expense.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_wrapper.dart';
import '../mocks/mock_provider.dart';

Expense _fakeExpense({required Employee employee}) {
  return Expense(
    id: 1,
    employeeId: [employee.id, employee.name],
    taxIds: const [],
    name: 'Lunch',
    date: '13-06-2025',
    productId: const [1, 'Meals'],
    paymentMode: 'own_account',
    activityIds: const [],
    companyId: const [1, 'Acme'],
    totalAmount: 100,
    taxAmount: 0,
    untaxAmount: 100,
    state: 'draft',
    description: 'Lunch',
    department: const [],
    manager: const [],
    attachment: const [],
    splitExpense: const [],
  );
}

void main() {
  late MockExpenseProvider expenseProvider;
  late MockCommonProvider commonProvider;
  late MockUserProvider userProvider;

  setUp(() {
    expenseProvider = MockExpenseProvider();
    commonProvider = MockCommonProvider();
    userProvider = MockUserProvider();
    registerFallbackValue(FakeBuildContext());
    registerFallbackValue(
      _fakeExpense(employee: Employee(id: 0, name: '', workPhone: null)),
    );

    when(() => expenseProvider.isLoading).thenReturn(false);
    when(
      () => expenseProvider.getExpenseAttachment(any()),
    ).thenAnswer((_) async {});

    when(() => commonProvider.isShow).thenReturn(false);
    when(() => commonProvider.isLoading).thenReturn(false);
    when(() => commonProvider.categoryShow).thenReturn(false);
    when(
      () => commonProvider.employeeController,
    ).thenReturn(TextEditingController());
    when(
      () => commonProvider.discriptionController,
    ).thenReturn(TextEditingController());
    when(
      () => commonProvider.priceController,
    ).thenReturn(TextEditingController());
    when(
      () => commonProvider.dateController,
    ).thenReturn(TextEditingController());
    when(() => commonProvider.note).thenReturn(TextEditingController());
    when(
      () => commonProvider.paidBy,
    ).thenReturn(TextEditingController(text: 'own_account'));
    when(() => commonProvider.manager).thenReturn(TextEditingController());
    when(() => commonProvider.company).thenReturn(TextEditingController());
    when(
      () => commonProvider.categoryController,
    ).thenReturn(TextEditingController());
    when(() => commonProvider.employeeList).thenReturn([]);
    when(() => commonProvider.categoryList).thenReturn([]);
    when(() => commonProvider.selectedCategory).thenReturn(null);
    when(() => commonProvider.selectedTax).thenReturn([]);
    when(() => commonProvider.totalTax).thenReturn([]);
    when(() => commonProvider.taxAmount).thenReturn(0.0);
    when(() => commonProvider.disposeInTax()).thenReturn(null);
    when(() => commonProvider.getFullTax()).thenAnswer((_) async {});
    when(() => commonProvider.initialTax(any())).thenAnswer((_) async {});
    when(() => commonProvider.initial(any())).thenReturn(null);

    when(() => userProvider.isAdmin).thenReturn(true);
  });

  testWidgets("a non-admin cannot change the expense's employee", (
    WidgetTester tester,
  ) async {
    final employee = Employee(id: 1, name: 'fake', workPhone: '2232');
    when(() => userProvider.isAdmin).thenReturn(false);
    when(() => commonProvider.selctedEmployee).thenReturn(employee);

    await tester.pumpWidget(
      wrapWithProviders(
        child: EditExpense(currentExpense: _fakeExpense(employee: employee)),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();

    expect(find.text('fake'), findsOneWidget);

    // Locked: no in-field search box for the employee, since a non-admin
    // may not change whose expense this is.
    final employeeField = find.ancestor(
      of: find.text('fake'),
      matching: find.byType(TextField),
    );
    expect(employeeField, findsNothing);
  });

  testWidgets("an admin can still change the expense's employee", (
    WidgetTester tester,
  ) async {
    final employee = Employee(id: 1, name: 'fake', workPhone: '2232');
    when(() => userProvider.isAdmin).thenReturn(true);
    when(() => commonProvider.selctedEmployee).thenReturn(employee);

    await tester.pumpWidget(
      wrapWithProviders(
        child: EditExpense(currentExpense: _fakeExpense(employee: employee)),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    // The employee field is a skeleton until the screen's own load is over.
    await tester.pumpAndSettle();

    expect(find.text('fake'), findsOneWidget);

    // Open: an admin's employee field is a genuine, editable search box —
    // the current value sits inside a real TextField, not a locked Text.
    final employeeField = find.ancestor(
      of: find.text('fake'),
      matching: find.byType(TextField),
    );
    expect(employeeField, findsOneWidget);
  });
}
