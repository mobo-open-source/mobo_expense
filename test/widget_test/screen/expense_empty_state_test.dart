import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/expense/expenses_screen.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_wrapper.dart';
import '../mocks/mock_provider.dart';

/// The empty list must always say something. A raw `Lottie.asset` in this
/// spot used to throw while building when the animation could not be decoded,
/// which left the page blank under an "1 Active" filter badge.
void main() {
  late MockExpenseProvider expenseProvider;
  late MockCommonProvider commonProvider;
  late MockUserProvider userProvider;

  setUp(() {
    expenseProvider = MockExpenseProvider();
    commonProvider = MockCommonProvider();
    userProvider = MockUserProvider();
    registerFallbackValue(FakeBuildContext());

    when(() => expenseProvider.isLoading).thenReturn(false);
    when(() => expenseProvider.isInitialLoading).thenReturn(false);
    // hasLoadedExpenses is hard-coded true on the mock, so it needs no stub.
    when(() => expenseProvider.loadedExpense).thenReturn([]);
    when(() => expenseProvider.expenses).thenReturn([]);
    when(() => expenseProvider.fkTogle).thenReturn(0);
    when(() => expenseProvider.canGoNext).thenReturn(false);
    when(() => expenseProvider.canGoPrevious).thenReturn(false);
    when(() => expenseProvider.paginationText).thenReturn('0/0');
    when(() => expenseProvider.odooVersion).thenReturn('19');
    when(() => commonProvider.selectedCategoryList).thenReturn({});
    when(
      () => commonProvider.fromDateController,
    ).thenReturn(TextEditingController());
    when(() => userProvider.isAdmin).thenReturn(false);
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: const ExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    await tester.pump();
  }

  testWidgets('an unfiltered empty list explains itself', (tester) async {
    when(() => commonProvider.domain).thenReturn([]);

    await pumpScreen(tester);

    expect(find.text('No Expenses Found'), findsOneWidget);
    expect(find.text('You have no expenses yet'), findsOneWidget);
    // Nothing to clear, so no clear button — only a retry.
    expect(find.text('Clear Filter'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a filter with no matches says so and offers to clear it', (
    tester,
  ) async {
    when(() => commonProvider.domain).thenReturn([
      ['employee_id', '=', 7],
    ]);

    await pumpScreen(tester);

    expect(find.text('No Expenses Found'), findsOneWidget);
    expect(find.text('No expenses match your current filter'), findsOneWidget);
    // A filtered list offers the way out of the filter, not a plain retry.
    expect(find.text('Clear Filter'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });
}
