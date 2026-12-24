import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/shared/widgets/list_empty_state.dart';
import 'package:mocktail/mocktail.dart';

import '../mocks/mock.dart';

/// A list that failed to load must say so. It used to come back empty, which
/// the screens word as "no expenses" or "nothing matches your filter" — wrong
/// when the real cause is a dropped connection or a server error.
void main() {
  late MockServices services;
  late ExpenseProvider provider;

  void failWith(Object error, {bool search = false}) {
    when(
      () => search
          ? services.gettingExpensePagination(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              isAdmin: any(named: 'isAdmin'),
              filter: any(named: 'filter'),
              search: any(named: 'search'),
            )
          : services.gettingExpensePagination(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              isAdmin: any(named: 'isAdmin'),
              isApproved: any(named: 'isApproved'),
              filter: any(named: 'filter'),
            ),
    ).thenThrow(error);
  }

  void succeedEmpty() {
    // Stubbing over a `thenThrow` would run that throw inside `when`.
    reset(services);
    when(
      () => services.gettingExpensePagination(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
        isAdmin: any(named: 'isAdmin'),
        isApproved: any(named: 'isApproved'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer((_) async => <Expense>[]);
    when(
      () => services.getExpenseCount(
        isAdmin: any(named: 'isAdmin'),
        isApproved: any(named: 'isApproved'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer((_) async => 0);
  }

  setUp(() {
    services = MockServices();
    provider = ExpenseProvider(services: services);
  });

  group('expense list', () {
    test('a network failure is reported, not shown as an empty list', () async {
      failWith(const SocketException('Network is unreachable'));

      await provider.loadExpenses();

      expect(provider.loadedExpense, isEmpty);
      expect(provider.listLoadError, isNotNull);
      expect(provider.listLoadError, contains('internet'));
      expect(provider.isLoading, isFalse);
    });

    test('a timeout is reported', () async {
      failWith(TimeoutException('slow'));

      await provider.loadExpenses();

      expect(provider.listLoadError, contains('timed out'));
    });

    test('a failed search is reported too', () async {
      failWith(const SocketException('Network is unreachable'), search: true);

      await provider.gettingSearchedExpense('food', reset: true);

      expect(provider.listLoadError, isNotNull);
      expect(provider.loadedExpense, isEmpty);
      expect(provider.isLoading, isFalse);
    });

    test('the error is cleared by the next successful load', () async {
      failWith(const SocketException('down'));
      await provider.loadExpenses();
      expect(provider.listLoadError, isNotNull);

      succeedEmpty();
      await provider.loadExpenses();

      expect(provider.listLoadError, isNull);
    });
  });

  group('approvals list', () {
    test('a failure is reported and cleared on success', () async {
      failWith(const SocketException('down'));
      await provider.loadExpensesApproval(isApproved: true, admin: true);
      expect(provider.approvalLoadError, isNotNull);
      expect(provider.approvalExpense, isEmpty);

      succeedEmpty();
      await provider.loadExpensesApproval(isApproved: true, admin: true);
      expect(provider.approvalLoadError, isNull);
    });
  });

  group('empty state', () {
    Future<void> pump(
      WidgetTester tester, {
      String? error,
      bool filtered = false,
      VoidCallback? onRetry,
      VoidCallback? onClear,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MoboListEmptyState(
              entityPlural: 'Expenses',
              isFiltered: filtered,
              errorMessage: error,
              onRetry: onRetry,
              onClearFilters: onClear,
            ),
          ),
        ),
      );
    }

    testWidgets('a load failure shows its reason and a retry', (tester) async {
      var retried = 0;
      await pump(
        tester,
        error: 'No internet. Check your connection.',
        // A filter in force must not turn the failure into "no match".
        filtered: true,
        onRetry: () => retried++,
      );

      expect(find.text('Could not load expenses'), findsOneWidget);
      expect(find.text('No internet. Check your connection.'), findsOneWidget);
      expect(find.text('No Expenses Found'), findsNothing);
      expect(find.text('Clear Filter'), findsNothing);

      await tester.tap(find.text('Retry'));
      expect(retried, 1);
    });

    testWidgets('without an error the old wording is unchanged', (
      tester,
    ) async {
      await pump(tester, filtered: true, onClear: () {});

      expect(find.text('No Expenses Found'), findsOneWidget);
      expect(
        find.text('No expenses match your current filter'),
        findsOneWidget,
      );
      expect(find.text('Clear Filter'), findsOneWidget);
    });
  });
}
