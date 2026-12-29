import 'package:flutter/material.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/services/sign_out_scope.dart';
import 'package:mobo_expenses/core/utils/snackbar.dart';
import 'package:mobo_expenses/shared/widgets/snackbars/custom_snackbar.dart';

/// Pumps a bare app and hands back a context under a ScaffoldMessenger.
Future<BuildContext> _pumpHost(WidgetTester tester) async {
  late BuildContext captured;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          captured = context;
          return const Scaffold(body: SizedBox.shrink());
        },
      ),
    ),
  );
  return captured;
}

void main() {
  tearDown(SignOutScope.end);

  test('the scope opens and closes', () {
    expect(SignOutScope.isSigningOut, isFalse);
    SignOutScope.begin();
    expect(SignOutScope.isSigningOut, isTrue);
    SignOutScope.end();
    expect(SignOutScope.isSigningOut, isFalse);
  });

  test('the scope closes itself once the grace period elapses', () {
    fakeAsync((async) {
      SignOutScope.begin(graceperiod: const Duration(seconds: 5));
      expect(SignOutScope.isSigningOut, isTrue);
      async.elapse(const Duration(seconds: 5));
      expect(SignOutScope.isSigningOut, isFalse);
    });
  });

  testWidgets('a failure from a cancelled request is not shown while signing '
      'out', (tester) async {
    final context = await _pumpHost(tester);

    SignOutScope.begin();
    CustomSnackbar.showError(context, 'Session expired');
    await tester.pump();

    expect(find.text('Session expired'), findsNothing);

    // Closed before the test ends, so its grace timer is not left pending.
    SignOutScope.end();
  });

  testWidgets('the logout confirmation still shows while signing out', (
    tester,
  ) async {
    final context = await _pumpHost(tester);

    SignOutScope.begin();
    CustomSnackbar.showSuccess(context, 'Logged out successfully');
    await tester.pump();

    expect(find.text('Logged out successfully'), findsOneWidget);

    // Closed before the test ends, so its grace timer is not left pending.
    SignOutScope.end();
  });

  testWidgets('errors are reported again once the scope closes', (
    tester,
  ) async {
    final context = await _pumpHost(tester);

    SignOutScope.begin();
    SignOutScope.end();
    CustomSnackbar.showError(context, 'Something went wrong');
    await tester.pump();

    expect(find.text('Something went wrong'), findsOneWidget);
  });

  testWidgets('the message explaining the sign-out still shows while signing '
      'out', (tester) async {
    final context = await _pumpHost(tester);

    // What a cold start with an expired database does: sign out, then show
    // why on the login screen, all inside the grace period.
    SignOutScope.begin();
    CustomSnackbar.showError(
      context,
      'This database has expired.',
      ignoreSignOutScope: true,
    );
    await tester.pump();

    expect(find.text('This database has expired.'), findsOneWidget);

    // Closed before the test ends, so its grace timer is not left pending.
    SignOutScope.end();
  });

  testWidgets('the plain snackbar helper is suppressed too', (tester) async {
    final context = await _pumpHost(tester);

    SignOutScope.begin();
    showSnackBar(context, 'error,fetching employee error');
    await tester.pump();

    expect(find.text('error,fetching employee error'), findsNothing);

    // Closed before the test ends, so its grace timer is not left pending.
    SignOutScope.end();
  });
}
