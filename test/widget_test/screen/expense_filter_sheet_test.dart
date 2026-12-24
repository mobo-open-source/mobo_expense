import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/features/home/expense/widget/expense_filter_sheet.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../mocks/mock_provider.dart';

void main() {
  setUpAll(() {
    registerFallbackValue(ExpenseCategory(id: 0, name: ''));
    // `any()` on the date controller parameter needs a value to stand in.
    registerFallbackValue(TextEditingController());
  });

  late MockCommonProvider commonProvider;
  late TextEditingController dateController;

  final food = ExpenseCategory(id: 1, name: 'Food');

  setUp(() {
    commonProvider = MockCommonProvider();
    dateController = TextEditingController();
    when(() => commonProvider.fromDateController).thenReturn(dateController);
    when(() => commonProvider.categoryList).thenReturn([food]);
    when(() => commonProvider.selectedCategoryList).thenReturn({});
    when(() => commonProvider.employeeList).thenReturn([]);
    when(() => commonProvider.selctedEmployee).thenReturn(null);
    when(() => commonProvider.gettingTypedList(any())).thenAnswer((_) async {});
  });

  Future<void> pumpSheet(
    WidgetTester tester, {
    bool isAdmin = true,
    bool isApprover = true,
    int? odooMajor = 19,
    String? groupBy,
    void Function(String?)? onApply,
    Color? primary,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: primary == null ? null : ThemeData(primaryColor: primary),
        home: Scaffold(
          body: ChangeNotifierProvider<CommonProvider>.value(
            value: commonProvider,
            child: ExpenseFilterSheet(
              isAdmin: isAdmin,
              isApprover: isApprover,
              odooMajor: odooMajor,
              groupByField: groupBy,
              onApply: onApply ?? (_) {},
              onClearAll: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('filter tab', () {
    testWidgets('offers the filters this server actually has', (tester) async {
      await pumpSheet(tester, odooMajor: 19);

      // Odoo 19's own search view.
      expect(find.text('My Expenses'), findsOneWidget);
      expect(find.text('Paid by Company'), findsOneWidget);
      expect(find.text('Waiting Reimbursement'), findsOneWidget);
      // Belongs to the report workflow, which 19 dropped.
      expect(find.text('To Report'), findsNothing);
    });

    testWidgets('offers the report filters on 18', (tester) async {
      await pumpSheet(tester, odooMajor: 18);

      expect(find.text('To Report'), findsOneWidget);
      expect(find.text('Under Validation'), findsOneWidget);
      expect(find.text('Paid by Company'), findsNothing);
    });

    testWidgets('My Team is hidden from someone who cannot approve', (
      tester,
    ) async {
      await pumpSheet(tester, isApprover: false);

      expect(find.text('My Team'), findsNothing);
    });

    testWidgets('tapping a filter toggles it on the provider', (tester) async {
      when(() => commonProvider.toggleFilter(any())).thenReturn(null);

      await pumpSheet(tester);
      await tester.tap(find.text('My Expenses'));
      await tester.pump();

      // Odoo 19's own name for the filter.
      verify(() => commonProvider.toggleFilter('my_open_expenses')).called(1);
    });

    testWidgets('carries the date range and nothing else', (tester) async {
      await pumpSheet(tester);

      expect(find.text('Expense Date'), findsOneWidget);
      // Employee and category are Group By options now: narrowing by one
      // there says the same thing and shows what else is in the list.
      expect(find.text('Employee'), findsNothing);
      expect(find.text('Category'), findsNothing);
    });
  });

  group('date range', () {
    // An empty date reads like an unselected option chip: its label, a
    // calendar icon and a neutral outline (set, it turns accent-coloured).
    const labels = {
      'filter_date_from': 'Start Date',
      'filter_date_to': 'End Date',
    };

    for (final entry in labels.entries) {
      final key = entry.key;
      testWidgets(
        '$key shows its label, a calendar icon and a neutral outline',
        (tester) async {
          await pumpSheet(tester);

          final field = find.byKey(Key(key));
          expect(
            find.descendant(of: field, matching: find.text(entry.value)),
            findsOneWidget,
          );

          final icon = tester.widget<HugeIcon>(
            find.descendant(of: field, matching: find.byType(HugeIcon)),
          );
          expect(icon.icon, HugeIcons.strokeRoundedCalendar03);
          expect(icon.color, Colors.grey[600]);

          final chip = tester.widget<Material>(
            find.descendant(of: field, matching: find.byType(Material)).first,
          );
          final shape = chip.shape! as RoundedRectangleBorder;
          expect(shape.side.color, Colors.grey[300]);
        },
      );
    }

    testWidgets('no cross while there is no date to clear', (tester) async {
      await pumpSheet(tester);

      expect(find.byKey(const Key('filter_date_from_clear')), findsNothing);
      expect(find.byKey(const Key('filter_date_to_clear')), findsNothing);
    });

    testWidgets('a cross appears once a date is picked', (tester) async {
      dateController.text = '12-10-2026';
      await pumpSheet(tester);

      final cross = find.byKey(const Key('filter_date_from_clear'));
      expect(cross, findsOneWidget);
      expect(find.text('12-10-2026'), findsOneWidget);
      // Only the end that has a date gets one.
      expect(find.byKey(const Key('filter_date_to_clear')), findsNothing);

      // Light mode: a quiet grey cross, as in the rental app's sheet. The
      // picked date itself is what turns brand-coloured.
      final icon = tester.widget<Icon>(
        find.descendant(of: cross, matching: find.byType(Icon)),
      );
      expect(icon.icon, Icons.clear);
      expect(icon.color, Colors.grey[600]);
    });

    testWidgets('the cross clears the date without opening the picker', (
      tester,
    ) async {
      when(() => commonProvider.changeDate(any(), any())).thenAnswer((call) {
        (call.positionalArguments[0] as TextEditingController).text =
            call.positionalArguments[1] as String;
      });
      dateController.text = '12-10-2026';
      await pumpSheet(tester);

      // The date row is the last thing on a long tab, below the fold of the
      // test surface; a person would scroll to it.
      final cross = find.byKey(const Key('filter_date_from_clear'));
      await tester.ensureVisible(cross);
      await tester.pumpAndSettle();

      await tester.tap(cross);
      await tester.pumpAndSettle();

      verify(() => commonProvider.changeDate(dateController, '')).called(1);
      expect(dateController.text, isEmpty);
      expect(
        find.text('Select Start Date'),
        findsNothing,
        reason: 'the tap belonged to the cross, not to the button under it',
      );
    });

    testWidgets('tapping the date itself still opens the picker', (
      tester,
    ) async {
      dateController.text = '12-10-2026';
      await pumpSheet(tester);

      final date = find.text('12-10-2026');
      await tester.ensureVisible(date);
      await tester.pumpAndSettle();

      await tester.tap(date);
      await tester.pumpAndSettle();

      verifyNever(() => commonProvider.changeDate(any(), any()));
      expect(find.text('Select Start Date'), findsWidgets);
    });
  });

  group('group by tab', () {
    Future<void> openGroupByTab(WidgetTester tester) async {
      await tester.tap(find.text('Group By').first);
      await tester.pumpAndSettle();
    }

    testWidgets('lists the groupings this server supports', (tester) async {
      await pumpSheet(tester, odooMajor: 19);
      await openGroupByTab(tester);

      expect(find.byKey(const Key('group_by_none')), findsOneWidget);
      expect(find.byKey(const Key('group_by_employee_id')), findsOneWidget);
      // department_id only exists on hr.expense from 19.
      expect(find.byKey(const Key('group_by_department_id')), findsOneWidget);
    });

    testWidgets('18 is not offered a grouping its model lacks', (tester) async {
      await pumpSheet(tester, odooMajor: 18);
      await openGroupByTab(tester);

      expect(find.byKey(const Key('group_by_department_id')), findsNothing);
      expect(find.byKey(const Key('group_by_employee_id')), findsOneWidget);
    });

    testWidgets('the chosen grouping is applied only on Apply', (tester) async {
      String? applied;
      var applyCount = 0;

      await pumpSheet(
        tester,
        onApply: (g) {
          applied = g;
          applyCount++;
        },
      );
      await openGroupByTab(tester);

      final status = find.byKey(const Key('group_by_state'));
      await tester.ensureVisible(status);
      await tester.pumpAndSettle();
      await tester.tap(status);
      await tester.pumpAndSettle();
      // Picking it must not reload the list behind the sheet.
      expect(applyCount, 0);

      await tester.tap(find.byKey(const Key('filter_apply')));
      await tester.pumpAndSettle();

      expect(applied, 'state');
      expect(applyCount, 1);
    });

    testWidgets('None hands back a flat list', (tester) async {
      String? applied = 'state';

      await pumpSheet(tester, groupBy: 'state', onApply: (g) => applied = g);
      await openGroupByTab(tester);

      await tester.tap(find.byKey(const Key('group_by_none')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filter_apply')));
      await tester.pumpAndSettle();

      expect(applied, isNull);
    });
  });
}
