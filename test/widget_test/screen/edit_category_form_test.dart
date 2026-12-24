import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/category/edit/edit_screen.dart';
import 'package:mobo_expenses/model/categories_full.dart';
import 'package:mobo_expenses/model/tax_model.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../mocks/mock_provider.dart';

CategoriesFullModel _category() => CategoriesFullModel(
  id: 7,
  name: 'Travel',
  defaultCode: 'TRV',
  description: 'Flights only',
  listPrice: 20,
  standardPrice: 10,
  supplierTaxes: '1, 2',
  taxId: const [1, 2],
  categId: 1,
  categName: 'All',
);

void main() {
  late MockCommonProvider common;

  setUp(() {
    common = MockCommonProvider();

    when(() => common.isLoading).thenReturn(false);
    when(() => common.productCategoryLoading).thenReturn(false);
    when(() => common.gettingfulltaxloading).thenReturn(false);
    when(() => common.productCategory).thenReturn([
      {'id': 1, 'display_name': 'All'},
      {'id': 2, 'display_name': 'All / Expenses'},
    ]);
    when(() => common.totalTaxWithoutCompany).thenReturn([
      TaxModel(id: 1, name: 'VAT 5%'),
      TaxModel(id: 2, name: 'VAT 10%'),
      TaxModel(id: 3, name: 'VAT 15%'),
    ]);
    when(() => common.gettingProductCategory()).thenAnswer((_) async {});
    when(() => common.getFullTaxWithoutCompany()).thenAnswer((_) async {});
    when(
      () => common.getAllCategory(reset: any(named: 'reset')),
    ).thenAnswer((_) async {});
  });

  Future<void> pumpEdit(WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<CommonProvider>.value(
        value: common,
        child: MaterialApp(home: EditCategoryScreen(category: _category())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder updateButton() => find.byKey(const Key('button_container'));
  bool updateIsLive(WidgetTester tester) =>
      tester.widget<TextButton>(updateButton()).onPressed != null;

  Future<void> typeInto(
    WidgetTester tester,
    String current,
    String text,
  ) async {
    await tester.enterText(find.widgetWithText(TextField, current), text);
    await tester.pump();
  }

  void stubUpdate(Future<bool> Function(Map<String, dynamic> data) answer) {
    when(
      () => common.updateCategory(
        id: any(named: 'id'),
        data: any(named: 'data'),
      ),
    ).thenAnswer(
      (i) => answer(i.namedArguments[#data] as Map<String, dynamic>),
    );
  }

  group('Update is live only for an edited, valid category', () {
    testWidgets('is off for a category that has not been touched', (
      tester,
    ) async {
      await pumpEdit(tester);
      expect(find.text('Edit Category'), findsOneWidget);
      expect(updateIsLive(tester), isFalse);
    });

    testWidgets(
      'comes on once something is edited and off when it is put back',
      (tester) async {
        await pumpEdit(tester);

        await typeInto(tester, 'Travel', 'Trips');
        expect(updateIsLive(tester), isTrue);

        await typeInto(tester, 'Trips', 'Travel');
        expect(updateIsLive(tester), isFalse);
      },
    );

    testWidgets('typing a price the same way is not an edit', (tester) async {
      await pumpEdit(tester);

      await typeInto(tester, '10.0', '10');
      await typeInto(tester, '20.0', '20,0');

      expect(updateIsLive(tester), isFalse);
    });

    testWidgets('stays off, and says why, when the name is emptied', (
      tester,
    ) async {
      await pumpEdit(tester);

      await typeInto(tester, 'Travel', '');

      expect(updateIsLive(tester), isFalse);
      expect(find.text('Name is required'), findsOneWidget);
    });

    testWidgets('stays off for a price that is not a number', (tester) async {
      await pumpEdit(tester);

      await typeInto(tester, '10.0', 'abc');

      expect(updateIsLive(tester), isFalse);
      expect(find.text('Enter a valid number'), findsOneWidget);
    });

    testWidgets('an emptied optional field is an edit, and is allowed', (
      tester,
    ) async {
      await pumpEdit(tester);

      await typeInto(tester, 'TRV', '');

      expect(updateIsLive(tester), isTrue);
    });
  });

  group('saving', () {
    Future<void> tapUpdate(WidgetTester tester) async {
      await tester.ensureVisible(updateButton());
      await tester.tap(updateButton());
      await tester.pump();
    }

    testWidgets('sends only what changed', (tester) async {
      Map<String, dynamic>? sent;
      stubUpdate((data) async {
        sent = data;
        return false;
      });

      await pumpEdit(tester);
      await typeInto(tester, 'Travel', '  Trips ');
      await tapUpdate(tester);
      await tester.pump(const Duration(milliseconds: 500));

      // The taxes, the image and the parent used to be written back every
      // time, which replaced whatever had not finished loading with nothing.
      expect(sent, {'name': 'Trips'});
    });

    testWidgets('a price typed with a comma is sent as a number', (
      tester,
    ) async {
      Map<String, dynamic>? sent;
      stubUpdate((data) async {
        sent = data;
        return false;
      });

      await pumpEdit(tester);
      await typeInto(tester, '10.0', '12,5');
      await tapUpdate(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(sent, {'standard_price': 12.5});
    });

    testWidgets('saving before the taxes have loaded does not touch them', (
      tester,
    ) async {
      // The options load on a delay; the form is edited and saved before they
      // arrive. The selection comes from the category, not from the list.
      final optionsLoaded = Completer<void>();
      when(
        () => common.getFullTaxWithoutCompany(),
      ).thenAnswer((_) => optionsLoaded.future);

      Map<String, dynamic>? sent;
      stubUpdate((data) async {
        sent = data;
        return false;
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<CommonProvider>.value(
          value: common,
          child: MaterialApp(home: EditCategoryScreen(category: _category())),
        ),
      );
      await tester.pump();

      await typeInto(tester, 'Travel', 'Trips');
      await tapUpdate(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(sent, {'name': 'Trips'});
      expect(sent!.containsKey('supplier_taxes_id'), isFalse);

      optionsLoaded.complete();
      await tester.pump();
    });

    testWidgets(
      'shows the loading dialog while it runs, then a message when it fails',
      (tester) async {
        final gate = Completer<bool>();
        stubUpdate((_) => gate.future);

        await pumpEdit(tester);
        await typeInto(tester, 'Travel', 'Trips');
        await tapUpdate(tester);

        expect(find.text('Updating category...'), findsOneWidget);

        gate.complete(false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Updating category...'), findsNothing);
        expect(
          find.text('Could not update the category. Please try again.'),
          findsOneWidget,
        );
        expect(updateIsLive(tester), isTrue);
      },
    );

    testWidgets('an exception takes the loading dialog down too', (
      tester,
    ) async {
      stubUpdate((_) async => throw Exception('connection reset'));

      await pumpEdit(tester);
      await typeInto(tester, 'Travel', 'Trips');
      await tapUpdate(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Updating category...'), findsNothing);
      expect(
        find.text('Could not update the category. Please try again.'),
        findsOneWidget,
      );
    });

    testWidgets('a second tap while saving does not start a second save', (
      tester,
    ) async {
      final gate = Completer<bool>();
      stubUpdate((_) => gate.future);

      await pumpEdit(tester);
      await typeInto(tester, 'Travel', 'Trips');

      final onPressed = tester.widget<TextButton>(updateButton()).onPressed!;
      onPressed();
      onPressed();
      await tester.pump();

      verify(
        () => common.updateCategory(
          id: any(named: 'id'),
          data: any(named: 'data'),
        ),
      ).called(1);

      gate.complete(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    });
  });
}
