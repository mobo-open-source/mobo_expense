import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/edit_expense/edit_expense.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mocktail/mocktail.dart';
import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';

import '../helpers/test_wrapper.dart';
import '../mocks/mock_provider.dart';

Expense _expense() => Expense(
  id: 1,
  employeeId: const [1, 'fake'],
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
  description: '',
  department: const [],
  manager: const [],
  attachment: const [],
  splitExpense: const [],
);

/// An [ExpenseProvider] stand-in that really notifies, so a test can play the
/// part of the lists reloading behind the screen.
class _LiveExpenseProvider extends MockExpenseProvider {
  final List<VoidCallback> _listeners = [];

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  @override
  bool get hasListeners => _listeners.isNotEmpty;

  /// What `notifyListeners` does, which a mock cannot be asked for.
  void ping() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }
}

void main() {
  late MockExpenseProvider expenseProvider;
  late MockCommonProvider commonProvider;
  late MockUserProvider userProvider;

  setUp(() {
    expenseProvider = _LiveExpenseProvider();
    commonProvider = MockCommonProvider();
    userProvider = MockUserProvider();
    registerFallbackValue(_expense());

    final meals = ExpenseCategory(id: 1, name: 'Meals');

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
    ).thenReturn(TextEditingController(text: 'Lunch'));
    when(
      () => commonProvider.priceController,
    ).thenReturn(TextEditingController(text: '100.0'));
    when(
      () => commonProvider.dateController,
    ).thenReturn(TextEditingController(text: '13-06-2025'));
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
    when(() => commonProvider.categoryList).thenReturn([meals]);
    when(() => commonProvider.selectedCategory).thenReturn(meals);
    when(() => commonProvider.selectedTax).thenReturn([]);
    when(() => commonProvider.totalTax).thenReturn([]);
    when(() => commonProvider.taxAmount).thenReturn(0.0);
    when(() => commonProvider.getFullTax()).thenAnswer((_) async {});
    when(() => commonProvider.initialTax(any())).thenAnswer((_) async {});
    when(() => commonProvider.initial(any())).thenReturn(null);
    when(
      () => commonProvider.selctedEmployee,
    ).thenReturn(Employee(id: 1, name: 'fake', workPhone: '1'));

    when(() => userProvider.isAdmin).thenReturn(true);
  });

  /// The edit screen opened from a launcher page, so there is a route to leave.
  Future<void> pumpEdit(WidgetTester tester) async {
    await tester.pumpWidget(
      wrapWithProviders(
        child: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EditExpense(currentExpense: _expense()),
                ),
              ),
              child: const Text('open editor'),
            ),
          ),
        ),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    await tester.tap(find.text('open editor'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder updateButton() => find.byKey(const Key('button_container'));
  bool updateIsLive(WidgetTester tester) =>
      tester.widget<TextButton>(updateButton()).onPressed != null;

  Future<void> typeInto(
    WidgetTester tester,
    String current,
    String text,
  ) async {
    await tester.enterText(find.widgetWithText(TextFormField, current), text);
    await tester.pump();
  }

  group('Update is live only for an edited, complete form', () {
    testWidgets('is off for an expense that has not been touched', (
      tester,
    ) async {
      await pumpEdit(tester);
      expect(find.text('Edit Expense'), findsOneWidget);
      expect(updateIsLive(tester), isFalse);
    });

    testWidgets('comes on once something is edited', (tester) async {
      await pumpEdit(tester);

      await typeInto(tester, 'Lunch', 'Dinner');

      expect(updateIsLive(tester), isTrue);
    });

    testWidgets('goes off again when the edit is put back', (tester) async {
      await pumpEdit(tester);

      await typeInto(tester, 'Lunch', 'Dinner');
      expect(updateIsLive(tester), isTrue);

      await typeInto(tester, 'Dinner', 'Lunch');
      expect(updateIsLive(tester), isFalse);
    });

    testWidgets('typing the same amount another way is not an edit', (
      tester,
    ) async {
      await pumpEdit(tester);

      await typeInto(tester, '100.0', '100');

      expect(updateIsLive(tester), isFalse);
    });

    testWidgets('stays off, and says why, when the description is emptied', (
      tester,
    ) async {
      await pumpEdit(tester);

      await typeInto(tester, 'Lunch', '');

      expect(updateIsLive(tester), isFalse);
      expect(find.text('Please enter a description'), findsOneWidget);
    });

    testWidgets('stays off, and says why, for an amount of zero', (
      tester,
    ) async {
      await pumpEdit(tester);

      await typeInto(tester, '100.0', '0');

      expect(updateIsLive(tester), isFalse);
      expect(find.text('Please enter an amount above zero'), findsOneWidget);
    });

    testWidgets('stays off for an amount that is not a number', (tester) async {
      await pumpEdit(tester);

      await typeInto(tester, '100.0', 'abc');

      expect(updateIsLive(tester), isFalse);
    });

    testWidgets('a comma decimal is accepted', (tester) async {
      await pumpEdit(tester);

      await typeInto(tester, '100.0', '12,5');

      expect(updateIsLive(tester), isTrue);
    });

    testWidgets('comes on for an edit to the notes alone', (tester) async {
      await pumpEdit(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Add your comments..'),
        'x',
      );
      await tester.pump();

      expect(commonProvider.note.text, 'x');
      expect(updateIsLive(tester), isTrue);
    });
  });

  group('leaving', () {
    testWidgets('with nothing edited goes straight back, with no prompt', (
      tester,
    ) async {
      await pumpEdit(tester);

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('open editor'), findsOneWidget);
    });

    testWidgets('with an edit asks first, and Stay keeps the form', (
      tester,
    ) async {
      await pumpEdit(tester);
      await typeInto(tester, 'Lunch', 'Dinner');

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('fail')));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('Edit Expense'), findsOneWidget);
      expect(find.text('Dinner'), findsOneWidget);
    });

    testWidgets('with an edit, Leave goes back', (tester) async {
      await pumpEdit(tester);
      await typeInto(tester, 'Lunch', 'Dinner');

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('Success')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Edit Expense'), findsNothing);
      expect(find.text('open editor'), findsOneWidget);
    });
  });

  group('saving', () {
    void stubUpdate(Future<bool> Function() answer) {
      when(
        () => expenseProvider.updateExpense(
          any(),
          gettingAttachment: any(named: 'gettingAttachment'),
        ),
      ).thenAnswer((_) => answer());
    }

    Future<void> tapUpdate(WidgetTester tester) async {
      await tester.ensureVisible(updateButton());
      await tester.tap(updateButton());
      await tester.pump();
    }

    testWidgets(
      'shows the loading dialog while it runs, then a message when it fails',
      (tester) async {
        final gate = Completer<bool>();
        stubUpdate(() => gate.future);

        await pumpEdit(tester);
        await typeInto(tester, 'Lunch', 'Dinner');
        await tapUpdate(tester);

        expect(find.text('Updating...'), findsOneWidget);

        gate.complete(false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Updating...'), findsNothing);
        expect(
          find.text('Could not update the expense. Please try again.'),
          findsOneWidget,
        );
        // Still edited, so it can be tried again.
        expect(updateIsLive(tester), isTrue);
      },
    );

    testWidgets('an exception takes the loading dialog down too', (
      tester,
    ) async {
      stubUpdate(() async => throw Exception('connection reset'));

      await pumpEdit(tester);
      await typeInto(tester, 'Lunch', 'Dinner');
      await tapUpdate(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Updating...'), findsNothing);
      expect(
        find.text('Could not update the expense. Please try again.'),
        findsOneWidget,
      );
      expect(updateIsLive(tester), isTrue);
    });

    testWidgets('a second tap while saving does not start a second save', (
      tester,
    ) async {
      final gate = Completer<bool>();
      stubUpdate(() => gate.future);

      await pumpEdit(tester);
      await typeInto(tester, 'Lunch', 'Dinner');

      final onPressed = tester.widget<TextButton>(updateButton()).onPressed!;
      onPressed();
      onPressed();
      await tester.pump();

      verify(
        () => expenseProvider.updateExpense(
          any(),
          gettingAttachment: any(named: 'gettingAttachment'),
        ),
      ).called(1);

      gate.complete(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('sends the trimmed description and the parsed amount', (
      tester,
    ) async {
      Expense? sent;
      when(
        () => expenseProvider.updateExpense(
          any(),
          gettingAttachment: any(named: 'gettingAttachment'),
        ),
      ).thenAnswer((invocation) async {
        sent = invocation.positionalArguments.first as Expense;
        return false;
      });

      await pumpEdit(tester);
      await typeInto(tester, 'Lunch', '  Dinner  ');
      await typeInto(tester, '100.0', '12,5');
      await tapUpdate(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(sent?.name, 'Dinner');
      // `12,5` passed the check and then went out as null.
      expect(sent?.totalAmount, 12.5);
    });
  });

  group('the form while the lists reload', () {
    /// `refreshAfterExpenseChange` sets the shared loading flag for each list it
    /// reloads, and does it after the write — behind the loading dialog.
    void reload(
      WidgetTester tester,
      bool loading, {
      required void Function(bool) set,
    }) {
      set(loading);
      (expenseProvider as _LiveExpenseProvider).ping();
    }

    testWidgets('stays on screen while a save is running', (tester) async {
      var reloading = false;
      when(() => expenseProvider.isLoading).thenAnswer((_) => reloading);
      final gate = Completer<bool>();
      when(
        () => expenseProvider.updateExpense(
          any(),
          gettingAttachment: any(named: 'gettingAttachment'),
        ),
      ).thenAnswer((_) => gate.future);

      await pumpEdit(tester);
      await typeInto(tester, 'Lunch', 'Dinner');
      await tester.ensureVisible(updateButton());
      await tester.tap(updateButton());
      await tester.pump();
      expect(find.text('Updating...'), findsOneWidget);

      // The list, the totals, the approvals: several reloads, one after
      // another, each of which used to swap the form for skeletons.
      for (var i = 0; i < 3; i++) {
        reload(tester, true, set: (v) => reloading = v);
        await tester.pump();
        expect(
          find.text('Employee Details'),
          findsOneWidget,
          reason: 'the form was replaced during reload $i',
        );
        expect(find.byType(ShimmerBox), findsNothing);

        reload(tester, false, set: (v) => reloading = v);
        await tester.pump();
      }

      gate.complete(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('shows its skeleton only while the form itself loads', (
      tester,
    ) async {
      final attachment = Completer<void>();
      when(
        () => expenseProvider.getExpenseAttachment(any()),
      ).thenAnswer((_) => attachment.future);

      await pumpEdit(tester);

      expect(find.byType(ShimmerBox), findsWidgets);
      expect(find.text('Employee Details'), findsNothing);

      attachment.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(ShimmerBox), findsNothing);
      expect(find.text('Employee Details'), findsOneWidget);
    });

    testWidgets('is not swapped for skeletons by a reload once it has loaded', (
      tester,
    ) async {
      var reloading = false;
      when(() => expenseProvider.isLoading).thenAnswer((_) => reloading);

      await pumpEdit(tester);

      reload(tester, true, set: (v) => reloading = v);
      await tester.pump();

      expect(find.byType(ShimmerBox), findsNothing);
      expect(find.text('Employee Details'), findsOneWidget);
    });
  });
}
