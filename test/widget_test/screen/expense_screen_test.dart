import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/expense/expenses_screen.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mocktail/mocktail.dart';
import '../mocks/mock_provider.dart';
import '../helpers/test_wrapper.dart';

void main() {
  late MockExpenseProvider expenseProvider;
  late MockCommonProvider commonProvider;
  late MockUserProvider userProvider;

  setUp(() {
    expenseProvider = MockExpenseProvider();
    commonProvider = MockCommonProvider();
    userProvider = MockUserProvider();
    registerFallbackValue(FakeBuildContext());
    // The filter sheet fires this off without awaiting it.
    when(
      () => commonProvider.currentExpenseEmployee(),
    ).thenAnswer((_) async {});
    when(() => expenseProvider.isLoading).thenReturn(false);
    when(() => expenseProvider.isInitialLoading).thenReturn(false);
    when(() => expenseProvider.expenses).thenReturn([]);
    when(() => expenseProvider.loadedExpense).thenReturn([]);
    when(() => expenseProvider.fkTogle).thenReturn(0);
    when(() => expenseProvider.canGoNext).thenReturn(false);
    when(() => expenseProvider.canGoPrevious).thenReturn(false);
    when(() => expenseProvider.paginationText).thenReturn('1–0 of 0');
    when(() => commonProvider.domain).thenReturn([]);
    when(
      () => commonProvider.applyFilters(
        any(),
        odooMajor: any(named: 'odooMajor'),
        isApprover: any(named: 'isApprover'),
        isAdmin: any(named: 'isAdmin'),
        showAll: any(named: 'showAll'),
      ),
    ).thenAnswer((_) async {});
    when(() => commonProvider.selectedCategoryList).thenReturn({});
    when(
      () => commonProvider.fromDateController,
    ).thenReturn(TextEditingController());
    when(() => userProvider.isAdmin).thenReturn(true);
    when(
      () => expenseProvider.gettingSearchedExpense(
        any(),
        admin: any(named: 'admin'),
        filter: any(named: 'filter'),
        reset: any(named: 'reset'),
      ),
    ).thenAnswer((_) async {});
  });

  testWidgets('ExpensesScreen renders without crashing', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: const ExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );

    expect(find.byType(ExpensesScreen), findsOneWidget);
  });

  testWidgets('Expense list is displayed when expenses are available', (
    WidgetTester tester,
  ) async {
    final fakeExpenses = [
      Expense(
        id: 1,
        name: 'Lunch',
        date: '2025-01-10',
        paymentMode: 'Cash',
        totalAmount: 150,
        state: 'paid',
        employeeId: [1, 'John'],
        splitExpense: [],
        activityIds: [],
        companyId: [],
        attachment: [],
        department: [],
        description: "naas",
        manager: [],
        productId: [],
        taxAmount: 22,
        taxIds: [],
        untaxAmount: 222,
      ),
    ];

    when(() => expenseProvider.expenses).thenReturn(fakeExpenses);
    when(() => expenseProvider.loadedExpense).thenReturn(fakeExpenses);
    when(() => expenseProvider.isLoading).thenReturn(false);
    when(() => expenseProvider.isInitialLoading).thenReturn(false);

    await tester.pumpWidget(
      wrapWithProviders(
        child: const ExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );

    await tester.pump();
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('paid'), findsOneWidget);
  });

  testWidgets('checking refresh', (WidgetTester tester) async {
    final fakeExpenses = [
      Expense(
        id: 1,
        name: 'Lunch',
        date: '2025-01-10',
        paymentMode: 'Cash',
        totalAmount: 150,
        state: 'paid',
        employeeId: [1, 'John'],
        splitExpense: [],
        activityIds: [],
        companyId: [],
        attachment: [],
        department: [],
        description: "naas",
        manager: [],
        productId: [],
        taxAmount: 22,
        taxIds: [],
        untaxAmount: 222,
      ),
    ];

    when(() => expenseProvider.expenses).thenReturn(fakeExpenses);
    when(() => expenseProvider.loadedExpense).thenReturn(fakeExpenses);
    when(() => expenseProvider.isLoading).thenReturn(false);
    when(() => expenseProvider.isInitialLoading).thenReturn(false);
    when(
      () => expenseProvider.loadExpenses(
        reset: any(named: 'reset'),
        admin: any(named: 'admin'),
        isApproved: any(named: 'isApproved'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer((_) async {});

    await tester.pumpWidget(
      wrapWithProviders(
        child: const ExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );

    await tester.pump();

    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('paid'), findsOneWidget);
    final refresh = find.byType(RefreshIndicator);
    expect(refresh, findsOneWidget);
    await tester.drag(refresh, Offset(0, 300));
    await tester.pumpAndSettle();
    // Refresh reloads what is on screen with the filters in force; it used
    // to clear them, which silently widened the list.
    verifyNever(() => commonProvider.clearFilter());
    verify(
      () => expenseProvider.loadExpenses(
        reset: any(named: 'reset'),
        admin: any(named: 'admin'),
        isApproved: any(named: 'isApproved'),
        filter: any(named: 'filter'),
      ),
    ).called(greaterThanOrEqualTo(1));
  });

  testWidgets('Filter button opens bottom sheet apply', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: const ExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );

    when(() => commonProvider.isLoading).thenReturn(false);
    when(() => commonProvider.isShow).thenReturn(false);
    when(
      () => commonProvider.fromDateController,
    ).thenReturn(TextEditingController());

    when(
      () => commonProvider.employeeController,
    ).thenReturn(TextEditingController());

    final fakeEmplotee = [Employee(id: 1, name: 'dummy', workPhone: 'sss')];

    final fakeCategory = [ExpenseCategory(id: 1, name: "category")];
    when(() => commonProvider.employeeList).thenReturn(fakeEmplotee);
    when(() => commonProvider.categoryList).thenReturn(fakeCategory);
    when(() => commonProvider.clearFilter()).thenAnswer((_) {});
    when(
      () => expenseProvider.loadExpenses(
        reset: any(named: 'reset'),
        admin: any(named: 'admin'),
        isApproved: any(named: 'isApproved'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => commonProvider.getFilteredItems(any(), any(), any()),
    ).thenAnswer((_) async {});
    when(
      () => commonProvider.dateController,
    ).thenReturn(TextEditingController());
    when(() => commonProvider.selctedEmployee).thenReturn(fakeEmplotee[0]);
    when(() => commonProvider.selectedCategoryList).thenReturn({});

    /// Let initial frame complete
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));

    /// Find filter button by key
    final filterButton = find.byKey(const Key('filter_button'));
    expect(filterButton, findsOneWidget);
    await tester.tap(filterButton);
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const Key('filter_bottom_sheet_title')), findsOneWidget);

    expect(find.text("Expense Date"), findsWidgets);

    expect(find.text("Clear All"), findsOneWidget);
    expect(find.text("Apply"), findsOneWidget);

    final filterApply = find.byKey(Key("filter_apply"));

    expect(filterApply, findsOneWidget);
  });

  testWidgets('Filter button opens bottom sheet cancel', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: const ExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );

    when(() => commonProvider.isLoading).thenReturn(false);
    when(() => commonProvider.isShow).thenReturn(false);
    when(
      () => commonProvider.fromDateController,
    ).thenReturn(TextEditingController());

    when(
      () => commonProvider.employeeController,
    ).thenReturn(TextEditingController());

    final fakeEmplotee = [Employee(id: 1, name: 'dummy', workPhone: 'sss')];

    final fakeCategory = [ExpenseCategory(id: 1, name: "category")];

    when(() => commonProvider.employeeList).thenReturn(fakeEmplotee);
    when(() => commonProvider.categoryList).thenReturn(fakeCategory);
    when(() => commonProvider.clearFilter()).thenAnswer((_) {});
    when(
      () => expenseProvider.loadExpenses(
        reset: any(named: 'reset'),
        admin: any(named: 'admin'),
        isApproved: any(named: 'isApproved'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => commonProvider.getFilteredItems(any(), any(), any()),
    ).thenAnswer((_) async {});

    /// Let initial frame complete
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));

    /// Find filter button by key
    final filterButton = find.byKey(const Key('filter_button'));
    expect(filterButton, findsOneWidget);
    await tester.tap(filterButton);
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const Key('filter_bottom_sheet_title')), findsOneWidget);

    expect(find.text("Expense Date"), findsWidgets);
    expect(find.text("Clear All"), findsOneWidget);
    final filtercancel = find.byKey(Key("filter_cancel"));
    expect(filtercancel, findsOneWidget);
    await tester.tap(filtercancel);
    await tester.pump();
    // Clear All empties the whole search panel — Odoo's filters, the
    // pickers, the date range and the grouping — rather than the category
    // selection alone.
    verify(() => commonProvider.clearSearchPanel()).called(1);
    verify(() => expenseProvider.setGroupBy(null)).called(1);
    verify(
      () => expenseProvider.loadExpenses(
        reset: any(named: 'reset'),
        admin: any(named: 'admin'),
        isApproved: any(named: 'isApproved'),
        filter: any(named: 'filter'),
      ),
    ).called(greaterThanOrEqualTo(1));
  });

  testWidgets('Filter button opens bottom sheet apply', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: const ExpensesScreen(),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    final fromDateController = TextEditingController();
    final employeeController = TextEditingController();
    final dateController = TextEditingController();
    when(
      () => commonProvider.fromDateController,
    ).thenReturn(fromDateController);
    when(
      () => commonProvider.employeeController,
    ).thenReturn(employeeController);
    when(() => commonProvider.dateController).thenReturn(dateController);
    when(() => commonProvider.isLoading).thenReturn(false);
    when(() => commonProvider.isShow).thenReturn(false);
    final fakeEmplotee = [Employee(id: 1, name: 'dummy', workPhone: 'sss')];

    final fakeCategory = [ExpenseCategory(id: 1, name: "category")];
    when(() => commonProvider.employeeList).thenReturn(fakeEmplotee);
    when(() => commonProvider.categoryList).thenReturn(fakeCategory);
    when(() => commonProvider.clearFilter()).thenAnswer((_) {});
    when(
      () => expenseProvider.loadExpenses(
        reset: any(named: 'reset'),
        admin: any(named: 'admin'),
        isApproved: any(named: 'isApproved'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => commonProvider.getFilteredItems(
        any(),
        any(),
        any(),
        id: any(named: 'id'),
      ),
    ).thenAnswer((_) async {});
    when(() => commonProvider.selctedEmployee).thenReturn(fakeEmplotee[0]);
    when(() => commonProvider.selectedCategoryList).thenReturn({});
    when(() => expenseProvider.changeFkTogle(0)).thenAnswer((_) {});

    await tester.pump();
    await tester.pump(const Duration(seconds: 5));

    final filterButton = find.byKey(const Key('filter_button'));
    expect(filterButton, findsOneWidget);
    await tester.tap(filterButton);
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));

    expect(find.byKey(const Key('filter_bottom_sheet_title')), findsOneWidget);

    expect(find.text("Expense Date"), findsWidgets);

    expect(find.text("Clear All"), findsOneWidget);
    expect(find.text("Apply"), findsOneWidget);

    final filterApply = find.byKey(Key("filter_apply"));

    expect(filterApply, findsOneWidget);

    await tester.tap(filterApply);
    await tester.pump(const Duration(seconds: 5));

    verify(() => expenseProvider.changeFkTogle(0)).called(1);
    // Apply builds the domain from everything the panel holds, through the
    // catalog that knows what this server's filters mean.
    // Twice: once when the list first loads and seeds Odoo's default
    // "My Expenses" filter, and once for this Apply.
    verify(
      () => commonProvider.applyFilters(
        any(),
        odooMajor: any(named: 'odooMajor'),
        isApprover: any(named: 'isApprover'),
        isAdmin: any(named: 'isAdmin'),
        showAll: any(named: 'showAll'),
      ),
    ).called(2);
  });

  group('filter button', () {
    /// What the screen needs for the sheet to open. `endCount` is stubbed
    /// here because the mock leaves it null and the screen reads it as an int.
    void stubSheet() {
      when(() => expenseProvider.endCount).thenReturn(0);
      when(() => commonProvider.isLoading).thenReturn(false);
      when(() => commonProvider.isShow).thenReturn(false);
      when(
        () => commonProvider.employeeController,
      ).thenReturn(TextEditingController());
      when(() => commonProvider.employeeList).thenReturn([]);
      when(() => commonProvider.categoryList).thenReturn([]);
      when(() => commonProvider.selctedEmployee).thenReturn(null);
      when(
        () => commonProvider.dateController,
      ).thenReturn(TextEditingController());
      when(
        () => expenseProvider.loadExpenses(
          reset: any(named: 'reset'),
          admin: any(named: 'admin'),
          isApproved: any(named: 'isApproved'),
          filter: any(named: 'filter'),
        ),
      ).thenAnswer((_) async {});
    }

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

    /// A fixed amount of time rather than `pumpAndSettle`: something on this
    /// screen animates for as long as it is shown, so it never settles.
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    final title = find.byKey(const Key('filter_bottom_sheet_title'));
    final button = find.byKey(const Key('filter_button'));

    testWidgets('opens at once, without waiting on the employee fetch', (
      tester,
    ) async {
      stubSheet();
      // The wait that used to hold the sheet back: the employee call is still
      // outstanding when the sheet appears.
      final employeeLoaded = Completer<void>();
      when(
        () => commonProvider.currentExpenseEmployee(),
      ).thenAnswer((_) => employeeLoaded.future);

      await pumpScreen(tester);
      // The screen's own first load makes this call too; only the tap counts.
      clearInteractions(commonProvider);

      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 50));
      await settle(tester);

      expect(title, findsOneWidget, reason: 'the sheet did not wait');
      verify(() => commonProvider.currentExpenseEmployee()).called(1);
      expect(employeeLoaded.isCompleted, isFalse);

      employeeLoaded.complete();
      await settle(tester);
      expect(title, findsOneWidget, reason: 'one tap, one sheet');
    });

    testWidgets('can be opened again once the sheet has been dismissed', (
      tester,
    ) async {
      stubSheet();
      when(
        () => commonProvider.currentExpenseEmployee(),
      ).thenAnswer((_) async {});

      await pumpScreen(tester);

      await tester.tap(button);
      await settle(tester);
      expect(title, findsOneWidget);

      // The barrier above the sheet.
      await tester.tapAt(const Offset(20, 20));
      await settle(tester);
      expect(title, findsNothing);

      await tester.tap(button);
      await settle(tester);
      expect(title, findsOneWidget);
    });
  });
}
