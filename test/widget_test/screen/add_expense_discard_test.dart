import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/add_expense/add_expenses_screen.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expense_attachment_model.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mock.dart';
import '../helpers/test_wrapper.dart';
import '../mocks/mock_provider.dart';

/// Leaving a filled-in Create form asks first; leaving an untouched one does
/// not. "Untouched" means the user has changed nothing — category, taxes and
/// who paid live on a shared provider and can be left over from the last form,
/// and the employee is filled in by a server call after the screen opens.
void main() {
  late MockExpenseProvider expenseProvider;
  late MockCommonProvider commonProvider;
  late MockUserProvider userProvider;

  final meals = ExpenseCategory(id: 1, name: 'Meals');
  final travel = ExpenseCategory(id: 2, name: 'Travel');
  final ada = Employee(id: 1, name: 'Ada', workPhone: '1');

  late ExpenseCategory? category;
  late Employee? employee;
  late ExpenseAttachmentModel? receipt;
  late TextEditingController paidBy;

  setUp(() {
    expenseProvider = MockExpenseProvider();
    commonProvider = MockCommonProvider();
    userProvider = MockUserProvider();
    registerFallbackValue(FakeBuildContext());
    registerFallbackValue(FakeExpenseAttachment());

    // What the shared provider holds when the form opens: a category left from
    // an earlier form, and nobody selected yet.
    category = meals;
    employee = null;
    receipt = null;
    paidBy = TextEditingController(text: 'company_account');

    when(() => commonProvider.isShow).thenReturn(false);
    when(() => commonProvider.isLoading).thenReturn(false);
    when(() => commonProvider.categoryShow).thenReturn(false);
    when(
      () => commonProvider.employeeController,
    ).thenReturn(TextEditingController());
    when(() => commonProvider.paidBy).thenAnswer((_) => paidBy);
    when(() => commonProvider.employeeList).thenReturn([]);
    when(() => commonProvider.categoryList).thenReturn([meals, travel]);
    when(() => commonProvider.selectedCategory).thenAnswer((_) => category);
    when(() => commonProvider.selectedTax).thenReturn([]);
    when(() => commonProvider.totalTax).thenReturn([]);
    when(() => commonProvider.taxAmount).thenReturn(0.0);
    when(() => commonProvider.selctedEmployee).thenAnswer((_) => employee);
    // The server call that fills in the employee, as it happens after open.
    when(() => commonProvider.currentExpenseEmployee()).thenAnswer((_) async {
      employee = ada;
    });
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
    when(() => expenseProvider.attachment).thenAnswer((_) => receipt);

    when(() => userProvider.isAdmin).thenReturn(true);
  });

  /// The form opened from a launcher page, so there is a route to go back to.
  Future<void> openCreate(WidgetTester tester) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddExpensesScreen()),
              ),
              child: const Text('open creator'),
            ),
          ),
        ),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    await tester.tap(find.text('open creator'));
    await tester.pump();
    // Long enough for the employee and tax loads to finish.
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> typeInto(WidgetTester tester, int field, String text) async {
    await tester.enterText(find.byType(TextField).at(field), text);
    await tester.pump();
  }

  // The two inputs of the details card, in the order the screen builds them.
  const description = 1;
  const amount = 2;

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder warning() => find.text('Discard changes?');
  // The title in the app bar: the submit button carries the same words.
  Finder screen() => find.descendant(
    of: find.byType(AppBar),
    matching: find.text('Create Expense'),
  );

  group('an untouched form', () {
    testWidgets('goes back without asking', (tester) async {
      await openCreate(tester);

      await systemBack(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(warning(), findsNothing);
      expect(screen(), findsNothing);
      expect(find.text('open creator'), findsOneWidget);
    });

    testWidgets('a category left from an earlier form is not an edit', (
      tester,
    ) async {
      // `category` is already `meals` when the form opens (see setUp).
      await openCreate(tester);
      await systemBack(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(warning(), findsNothing);
    });

    testWidgets('the employee the screen fills in is not an edit', (
      tester,
    ) async {
      await openCreate(tester);
      expect(employee, ada, reason: 'the load did select someone');

      await systemBack(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(warning(), findsNothing);
    });

    testWidgets('spaces typed and nothing else are not an edit', (
      tester,
    ) async {
      await openCreate(tester);
      await typeInto(tester, description, '   ');

      await systemBack(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(warning(), findsNothing);
    });

    testWidgets('typed then cleared again is not an edit', (tester) async {
      await openCreate(tester);
      await typeInto(tester, description, 'Lunch');
      await typeInto(tester, description, '');

      await systemBack(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(warning(), findsNothing);
    });
  });

  group('a form with something in it', () {
    testWidgets('asks before the description is thrown away', (tester) async {
      await openCreate(tester);
      await typeInto(tester, description, 'Lunch');

      await systemBack(tester);

      expect(warning(), findsOneWidget);
      expect(screen(), findsOneWidget, reason: 'still here until answered');
    });

    testWidgets('asks for an amount on its own', (tester) async {
      await openCreate(tester);
      await typeInto(tester, amount, '150');

      await systemBack(tester);

      expect(warning(), findsOneWidget);
    });

    testWidgets('asks for a note on its own', (tester) async {
      await openCreate(tester);
      // The notes box is the last text field on the screen.
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'Client dinner');
      await tester.pump();

      await systemBack(tester);

      expect(warning(), findsOneWidget);
    });

    testWidgets('asks when a receipt has been picked', (tester) async {
      await openCreate(tester);
      receipt = ExpenseAttachmentModel(
        id: 0,
        name: 'receipt.pdf',
        mimetype: 'application/pdf',
        datas: 'AQID',
      );
      // Anything that rebuilds the screen, as picking a file does.
      await typeInto(tester, description, ' ');

      await systemBack(tester);

      expect(warning(), findsOneWidget);
    });

    testWidgets('asks when a different category has been chosen', (
      tester,
    ) async {
      await openCreate(tester);
      category = travel;
      await typeInto(tester, description, ' ');

      await systemBack(tester);

      expect(warning(), findsOneWidget);
    });

    testWidgets('asks when who paid has been changed', (tester) async {
      await openCreate(tester);
      paidBy.text = 'own_account';
      await typeInto(tester, description, ' ');

      await systemBack(tester);

      expect(warning(), findsOneWidget);
    });

    testWidgets('asks when an admin picks someone else as the employee', (
      tester,
    ) async {
      await openCreate(tester);
      employee = Employee(id: 9, name: 'Grace', workPhone: '9');
      await typeInto(tester, description, ' ');

      await systemBack(tester);

      expect(warning(), findsOneWidget);
    });

    testWidgets('typed text counts before the employee has even loaded', (
      tester,
    ) async {
      final neverLoads = Completer<void>();
      when(
        () => commonProvider.currentExpenseEmployee(),
      ).thenAnswer((_) => neverLoads.future);

      await openCreate(tester);
      await typeInto(tester, description, 'Lunch');

      await systemBack(tester);

      expect(warning(), findsOneWidget);
    });

    testWidgets('the on-screen back arrow asks too', (tester) async {
      await openCreate(tester);
      await typeInto(tester, description, 'Lunch');

      // The arrow is a GestureDetector at the start of the app bar.
      await tester.tapAt(const Offset(28, 28));
      await tester.pump(const Duration(milliseconds: 500));

      expect(warning(), findsOneWidget);
    });
  });

  group('answering the warning', () {
    testWidgets('Stay keeps the form and what was typed', (tester) async {
      await openCreate(tester);
      await typeInto(tester, description, 'Lunch');
      await systemBack(tester);

      await tester.tap(find.byKey(const Key('fail')));
      await tester.pump(const Duration(milliseconds: 500));

      expect(warning(), findsNothing);
      expect(screen(), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);
    });

    testWidgets('Leave goes back', (tester) async {
      await openCreate(tester);
      await typeInto(tester, description, 'Lunch');
      await systemBack(tester);

      await tester.tap(find.byKey(const Key('Success')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(screen(), findsNothing);
      expect(find.text('open creator'), findsOneWidget);
    });

    testWidgets('can be asked again after staying', (tester) async {
      await openCreate(tester);
      await typeInto(tester, description, 'Lunch');

      await systemBack(tester);
      await tester.tap(find.byKey(const Key('fail')));
      await tester.pump(const Duration(milliseconds: 500));

      await systemBack(tester);
      expect(warning(), findsOneWidget);
    });
  });
}
