import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/shared/widgets/forms/mobo_select_field.dart';

/// The filter sheet drives this field's search on the server, so results
/// arrive as a parent rebuild while the panel is open. Refreshing the overlay
/// straight from didUpdateWidget threw "setState() or markNeedsBuild() called
/// during build" on every keystroke.
void main() {
  testWidgets('open panel survives new options arriving from a rebuild', (
    tester,
  ) async {
    final options = ValueNotifier<List<MoboSelectOption<int>>>(const [
      MoboSelectOption(value: 1, label: 'Alice'),
    ]);
    addTearDown(options.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<List<MoboSelectOption<int>>>(
            valueListenable: options,
            builder: (context, value, _) => MoboSingleSelectField<int>(
              hintText: 'Search employees',
              searchable: true,
              onSearchChanged: (_) {},
              options: value,
              selected: null,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Search employees'));
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsOneWidget);

    // The "server" answers: a new list instance arrives while the panel is up.
    options.value = const [
      MoboSelectOption(value: 2, label: 'Bob'),
      MoboSelectOption(value: 3, label: 'Carol'),
    ];
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('Carol'), findsOneWidget);
  });
}
