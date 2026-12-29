import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/models/appsession.dart';
import 'package:mobo_expenses/core/services/biometric_service.dart';
import 'package:mobo_expenses/core/services/session_service.dart';
import 'package:mobo_expenses/features/login/widgets/app_lock_guard.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _session = AppSessionData(
  odooSession: OdooSession(
    id: 'sid',
    userId: 2,
    partnerId: 3,
    companyId: 1,
    allowedCompanies: const [],
    userLogin: 'admin',
    userName: 'Admin',
    userLang: 'en_US',
    userTz: 'UTC',
    isSystem: false,
    dbName: 'prod',
    serverVersion: '19',
  ),
  password: 'pw',
  serverUrl: 'https://a.example.com',
  database: 'prod',
);

void main() {
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 1, 1, 12);
    BiometricService.lastAuthenticatedAt = null;
    SharedPreferences.setMockInitialValues({'biometric_enabled': true});
    SessionService.instance.updateSession(_session);
  });

  tearDown(SessionService.instance.clearSession);

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
    AppLockGuard(
      clock: () => now,
      lockScreen: (unlock) => Material(
        child: TextButton(onPressed: unlock, child: const Text('LOCKED')),
      ),
      builder: (lockLayer) => MaterialApp(
        builder: (_, child) => lockLayer(child!),
        home: const Scaffold(body: TextField()),
      ),
    ),
  );

  Future<void> leaveFor(
    WidgetTester tester,
    Duration away, {
    void Function()? meanwhile,
  }) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    now = now.add(away);
    meanwhile?.call();
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  final locked = find.text('LOCKED');

  testWidgets('a short trip away does not lock', (tester) async {
    await pumpApp(tester);
    await leaveFor(tester, const Duration(seconds: 29));
    expect(locked, findsNothing);
  });

  testWidgets('locks after the grace period and keeps the page', (tester) async {
    await pumpApp(tester);
    await tester.enterText(find.byType(TextField), 'half typed');

    await leaveFor(tester, AppLockGuard.gracePeriod);
    expect(locked, findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(locked);
    await tester.pump();
    expect(locked, findsNothing);
    expect(find.text('half typed'), findsOneWidget);
  });

  testWidgets('back does nothing while locked', (tester) async {
    await pumpApp(tester);
    Navigator.of(tester.element(find.byType(TextField))).push(
      MaterialPageRoute<void>(builder: (_) => const Text('second page')),
    );
    await tester.pumpAndSettle();
    await leaveFor(tester, const Duration(minutes: 5));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(locked);
    await tester.pumpAndSettle();

    expect(find.text('second page'), findsOneWidget);
  });

  testWidgets('a clock moved back locks', (tester) async {
    await pumpApp(tester);
    await leaveFor(tester, const Duration(hours: -1));
    expect(locked, findsOneWidget);
  });

  testWidgets('passing the device PIN screen does not ask twice', (
    tester,
  ) async {
    await pumpApp(tester);
    await leaveFor(
      tester,
      const Duration(minutes: 1),
      meanwhile: () => BiometricService.lastAuthenticatedAt = now,
    );
    expect(locked, findsNothing);
  });

  testWidgets('no lock when the app lock is off', (tester) async {
    SharedPreferences.setMockInitialValues({'biometric_enabled': false});
    await pumpApp(tester);
    await leaveFor(tester, const Duration(hours: 1));
    expect(locked, findsNothing);
  });

  testWidgets('no lock when signed out', (tester) async {
    SessionService.instance.clearSession();
    await pumpApp(tester);
    await leaveFor(tester, const Duration(hours: 1));
    expect(locked, findsNothing);
  });
}
