import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/theme/app_theme.dart';
import 'package:mobo_expenses/shared/widgets/forms/mobo_text_field.dart';

/// The field's outline is drawn by its shell. The `TextField` inside must draw
/// none at all — and saying `border: InputBorder.none` is not enough, because
/// a null `focusedBorder` falls back to the theme's, which paints a second
/// outline inside the first as soon as the field is focused.
void main() {
  testWidgets('a focused field has one border, not two', (tester) async {
    final controller = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: MoboTextField(
            controller: controller,
            label: 'Expense Description',
            hintText: 'Enter Expense Title',
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    final decoration = tester
        .widget<TextField>(find.byType(TextField))
        .decoration!;

    expect(decoration.border, InputBorder.none);
    expect(decoration.enabledBorder, InputBorder.none);
    expect(decoration.focusedBorder, InputBorder.none);
    expect(decoration.errorBorder, InputBorder.none);
    expect(decoration.focusedErrorBorder, InputBorder.none);
  });

  testWidgets('the theme would otherwise supply that second border', (
    tester,
  ) async {
    // Why the test above matters: an unqualified field picks up a 2px primary
    // outline on focus from the theme.
    final themed = AppTheme.lightTheme.inputDecorationTheme.focusedBorder;
    expect(themed, isA<OutlineInputBorder>());
    expect((themed as OutlineInputBorder).borderSide.width, 2);
  });
}
