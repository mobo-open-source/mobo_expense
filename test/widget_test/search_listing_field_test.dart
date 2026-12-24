import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/widgets/textform_search_listing.dart';

/// Several screens use this field without passing a context — the description
/// box, the manager and company fields. It read `context!` on every tap, so
/// tapping any of them threw "Null check operator used on a null value".
void main() {
  Future<void> pumpField(
    WidgetTester tester, {
    required bool readOnly,
    bool? date,
    BuildContext? context,
    TextEditingController? controller,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: textFormSearchListingWidget(
            isDark: false,
            error: false,
            readOnly: readOnly,
            date: date,
            context: context,
            controller: controller,
            hintText: 'Description',
            isLeading: false,
            isSearching: false,
          ),
        ),
      ),
    );
  }

  testWidgets('an editable field without a context survives a tap', (
    tester,
  ) async {
    await pumpField(
      tester,
      readOnly: false,
      controller: TextEditingController(),
    );

    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a read-only field with no date picker survives a tap', (
    tester,
  ) async {
    // The manager and company fields: read-only, but not dates.
    await pumpField(
      tester,
      readOnly: true,
      controller: TextEditingController(),
    );

    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a date field with no context does not open a picker', (
    tester,
  ) async {
    await pumpField(
      tester,
      readOnly: true,
      date: true,
      controller: TextEditingController(),
    );

    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsNothing);
  });
}
