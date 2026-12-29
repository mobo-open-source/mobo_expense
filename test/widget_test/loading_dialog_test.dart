import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/shared/widgets/loaders/app_loading.dart';

/// A page that hands its context out, so a test can drive the dialogs.
Future<BuildContext> _pumpHost(WidgetTester tester) async {
  late BuildContext captured;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          captured = context;
          return const Scaffold(body: Text('host page'));
        },
      ),
    ),
  );
  return captured;
}

Future<void> _settle(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 400));

void main() {
  tearDown(AppLoadingDialog.hide);

  group('AppLoadingDialog.run', () {
    testWidgets('is up while the task runs and gone when it returns', (
      tester,
    ) async {
      final context = await _pumpHost(tester);
      final gate = Completer<int>();

      final result = AppLoadingDialog.run<int>(
        context,
        title: 'Saving thing',
        task: () => gate.future,
      );
      await tester.pump();
      expect(find.text('Saving thing'), findsOneWidget);

      gate.complete(7);
      expect(await result, 7);
      await _settle(tester);

      expect(find.text('Saving thing'), findsNothing);
      expect(find.text('host page'), findsOneWidget);
    });

    testWidgets(
      'is gone when the task throws, and the error still reaches the caller',
      (tester) async {
        final context = await _pumpHost(tester);
        final gate = Completer<void>();

        final result = AppLoadingDialog.run<void>(
          context,
          title: 'Saving thing',
          task: () => gate.future,
        );
        // Subscribed before the failure so it is not reported as unhandled.
        final outcome = expectLater(result, throwsA(isA<StateError>()));
        await tester.pump();
        expect(find.text('Saving thing'), findsOneWidget);

        gate.completeError(StateError('server fell over'));
        await outcome;
        await _settle(tester);

        expect(find.text('Saving thing'), findsNothing);
        expect(find.text('host page'), findsOneWidget);
      },
    );

    testWidgets(
      'is gone even when the task finishes before the dialog was ever drawn',
      (tester) async {
        final context = await _pumpHost(tester);

        // No frame between opening and closing: the dialog's first build has not
        // run when the task returns. The dialog used to appear afterwards and
        // stay for good.
        await AppLoadingDialog.run<int>(
          context,
          title: 'Saving thing',
          task: () async => 1,
        );
        await tester.pump();
        await _settle(tester);

        expect(find.text('Saving thing'), findsNothing);
        expect(find.text('host page'), findsOneWidget);
      },
    );

    testWidgets('does not take the screen underneath with it', (tester) async {
      final context = await _pumpHost(tester);

      await AppLoadingDialog.run<void>(context, task: () async {});
      await _settle(tester);
      await AppLoadingDialog.run<void>(context, task: () async {});
      await _settle(tester);

      expect(find.text('host page'), findsOneWidget);
    });
  });

  group('AppLoadingDialog.show / hide', () {
    testWidgets('hide with nothing open is a no-op', (tester) async {
      await _pumpHost(tester);
      expect(AppLoadingDialog.hide, returnsNormally);
      expect(AppLoadingDialog.isOpen, isFalse);
    });

    testWidgets('show then hide', (tester) async {
      final context = await _pumpHost(tester);

      AppLoadingDialog.show(context, title: 'Opening');
      await tester.pump();
      expect(find.text('Opening'), findsOneWidget);
      expect(AppLoadingDialog.isOpen, isTrue);

      AppLoadingDialog.hide(context);
      await _settle(tester);
      expect(find.text('Opening'), findsNothing);
      expect(AppLoadingDialog.isOpen, isFalse);
    });

    testWidgets('a second show while one is open does not stack another', (
      tester,
    ) async {
      final context = await _pumpHost(tester);

      AppLoadingDialog.show(context, title: 'Opening');
      AppLoadingDialog.show(context, title: 'Opening');
      await tester.pump();
      expect(find.text('Opening'), findsOneWidget);

      AppLoadingDialog.hide(context);
      await _settle(tester);
      expect(find.text('Opening'), findsNothing);
    });

    testWidgets(
      'can be shown again after its route was removed by a navigation',
      (tester) async {
        final context = await _pumpHost(tester);

        AppLoadingDialog.show(context, title: 'First');
        await tester.pump();
        expect(find.text('First'), findsOneWidget);

        // What a successful save does: replace everything, dialog included.
        late BuildContext next;
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (c) {
              next = c;
              return const Scaffold(body: Text('next page'));
            },
          ),
          (_) => false,
        );
        await _settle(tester);
        await _settle(tester);
        expect(find.text('next page'), findsOneWidget);
        expect(AppLoadingDialog.isOpen, isFalse);

        AppLoadingDialog.show(next, title: 'Second');
        await tester.pump();
        expect(find.text('Second'), findsOneWidget);
      },
    );
  });

  group('AppLoadingDialog.showHandled', () {
    testWidgets(
      'dismissing takes down the dialog and leaves a route pushed above it',
      (tester) async {
        final context = await _pumpHost(tester);

        final handle = AppLoadingDialog.showHandled(
          context,
          title: 'Switching',
        );
        await tester.pump();
        expect(find.text('Switching'), findsOneWidget);

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('totp page')),
          ),
        );
        await _settle(tester);
        await _settle(tester);

        handle.dismiss();
        await _settle(tester);

        expect(find.text('Switching'), findsNothing);
        expect(find.text('totp page'), findsOneWidget);
      },
    );

    testWidgets('dismissing twice is harmless', (tester) async {
      final context = await _pumpHost(tester);

      final handle = AppLoadingDialog.showHandled(context, title: 'Switching');
      await tester.pump();

      handle.dismiss();
      handle.dismiss();
      await _settle(tester);

      expect(find.text('host page'), findsOneWidget);
    });
  });
}
