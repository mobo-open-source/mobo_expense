import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/shared/widgets/dialogs/data_loss_warning_dialog.dart';

/// The dismiss button of the discard-changes dialog was drawn in grey, while
/// every other outlined button in the app takes the brand colour for its
/// border and label.
void main() {
  const brand = Color(0xFFC2185B);

  Future<void> open(WidgetTester tester, {Brightness? brightness}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: brightness ?? Brightness.light,
          primaryColor: brand,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => DataLossWarningDialog.show(
                context: context,
                title: 'Discard Changes?',
                message: 'You have unsaved changes.',
                confirmText: 'Discard',
                cancelText: 'Keep Editing',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    testWidgets('Keep Editing is outlined in the primary colour '
        '(${brightness.name})', (tester) async {
      await open(tester, brightness: brightness);

      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Keep Editing'),
      );
      final style = button.style!;

      expect(style.foregroundColor!.resolve({}), brand);
      expect(style.side!.resolve({})!.color, brand);
    });
  }

  testWidgets('Keep Editing closes the dialog with false', (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(primaryColor: brand),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await DataLossWarningDialog.show(
                  context: context,
                  title: 'Discard Changes?',
                  message: 'You have unsaved changes.',
                  confirmText: 'Discard',
                  cancelText: 'Keep Editing',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Keep Editing'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
    expect(find.text('Discard Changes?'), findsNothing);
  });

  testWidgets('Discard closes the dialog with true', (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(primaryColor: brand),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await DataLossWarningDialog.show(
                  context: context,
                  title: 'Discard Changes?',
                  message: 'You have unsaved changes.',
                  confirmText: 'Discard',
                  cancelText: 'Keep Editing',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(result, isTrue);
  });
}
