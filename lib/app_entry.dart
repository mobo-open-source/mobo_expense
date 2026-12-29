import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/constants/app_theme.dart';
import 'core/services/biometric_context_service.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/expense_access_service.dart';
import 'core/services/odoo_session_manager.dart';
import 'core/services/session_service.dart';
import 'core/utils/database_expiry.dart';
import 'features/home/loading.dart';
import 'features/login/pages/app_lock_screen.dart';
import 'features/login/pages/server_setup_screen.dart';
import 'shared/widgets/dialogs/module_missing_dialog.dart';
import 'shared/widgets/loaders/app_loading.dart';

/// Resolves saved authentication state before showing the app or login flow.
class AppEntry extends StatefulWidget {
  final bool skipBiometric;

  const AppEntry({super.key, this.skipBiometric = false});

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  /// The server checks. Null until the app lock (if any) has been passed, so
  /// nothing is fetched — and no dashboard frame is drawn — behind Face ID.
  Future<Map<String, dynamic>>? _initFuture;

  /// Null while the local state is being read, then whether the biometric
  /// lock has to be passed before anything else is shown.
  bool? _needsUnlock;
  bool _moduleDialogShown = false;

  @override
  void initState() {
    super.initState();
    ConnectivityService.instance.startMonitoring();
    _resolveLock();
  }

  /// Decides on the app lock from on-device state only (no network), so the
  /// Face ID prompt is the first thing a locked app shows. The server checks
  /// used to run first, with the dashboard skeleton on screen, and the lock
  /// only came up once they had all finished — and passing it then pushed a
  /// fresh AppEntry that ran every one of those checks a second time.
  Future<void> _resolveLock() async {
    await SessionService.instance.initialize();
    final prefs = await SharedPreferences.getInstance();
    final hasSession =
        SessionService.instance.currentSession != null &&
        await OdooSessionManager.isSessionValid();
    final biometricEnabled = prefs.getBool('biometric_enabled') ?? false;
    final skip =
        widget.skipBiometric || BiometricContextService().shouldSkipBiometric;

    if (!mounted) return;
    final locked = hasSession && biometricEnabled && !skip;
    setState(() {
      _needsUnlock = locked;
      if (!locked) _initFuture = _checkAuthStatus();
    });
  }

  void _onUnlocked() {
    setState(() {
      _needsUnlock = false;
      _initFuture = _checkAuthStatus();
    });
  }

  Future<Map<String, dynamic>> _checkAuthStatus() async {
    await SessionService.instance.initialize();
    final wasLoggedIn = SessionService.instance.currentSession != null;

    var sessionValid = false;
    var forceServerSetup = false;
    var signedOut = false;
    var moduleMissingOnResume = false;
    var isAdmin = false;

    if (wasLoggedIn) {
      sessionValid = await OdooSessionManager.isSessionValid();
      if (sessionValid) {
        try {
          final client = await OdooSessionManager.getClientEnsured();
          final sessionInfo = await client.callRPC(
            '/web/session/get_session_info',
            'call',
            {},
          );

          // Ahead of the module and access checks, on the response already in
          // hand, so no extra request is made. A session that was valid when it
          // was saved can belong to a database that has expired since; left
          // signed in, every start would find the same session again.
          if (sessionInfo is Map &&
              DatabaseExpiry.hasExpired(sessionInfo['expiration_date'])) {
            await OdooSessionManager.logout();
            signedOut = true;
            ExpenseAccessService.setPendingSignOutMessage(
              DatabaseExpiredException.message,
            );
          } else {
            final accessService = ExpenseAccessService();
            // Independent questions, asked together: one after the other they
            // were the bulk of the startup wait (each is a full round trip).
            // checkUserAccess and isAdministrator never throw, and their
            // answers are only used when the module turns out to be installed.
            final answers = await Future.wait<Object?>([
              accessService.isExpenseModuleInstalled(),
              accessService.checkUserAccess(),
              accessService.isAdministrator(),
            ]);
            final expenseInstalled = answers[0] as bool;
            final accessDenial = expenseInstalled
                ? answers[1] as AccessDenial?
                : null;

            if (expenseInstalled && accessDenial == null) {
              // Resolved here, while the entry spinner is still up, so the
              // startup screen draws the right bottom-bar tabs from its very
              // first frame instead of guessing and then changing them.
              isAdmin = answers[2] as bool;
              final current = await OdooSessionManager.getCurrentSession();
              if (current != null) {
                await SessionService.instance.storeAccount(
                  current,
                  current.password,
                  markAsCurrent: true,
                );
              }
            } else {
              // Clear a session that cannot run Expenses before showing a
              // notice. Leaving it active traps the user in the same dialog on
              // every application start.
              await OdooSessionManager.logout();
              signedOut = true;
              if (!expenseInstalled) {
                moduleMissingOnResume = true;
              } else if (accessDenial != null) {
                ExpenseAccessService.setPendingSignOutMessage(
                  accessDenial.message,
                );
              }
            }
          }
        } catch (_) {
          // A server/network failure is a configuration issue, not evidence
          // that the Expenses module is missing.
          forceServerSetup = true;
        }
      }
    }

    return {
      'isLoggedIn': wasLoggedIn && sessionValid && !signedOut,
      'forceServerSetup': forceServerSetup,
      'moduleMissingOnResume': moduleMissingOnResume,
      'isAdmin': isAdmin,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_needsUnlock == null) {
      // Reading local preferences only; continue the splash's plain colour
      // rather than a dashboard frame that a lock screen would then replace.
      return const Scaffold(backgroundColor: AppTheme.primaryColor);
    }
    if (_needsUnlock!) {
      return AppLockScreen(onAuthenticationSuccess: _onUnlocked);
    }

    return FutureBuilder<Map<String, dynamic>>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          // The startup frame itself, so resolving the session and loading the
          // dashboard are one continuous screen instead of a spinner followed by
          // a different layout.
          return const Loading(startLoading: false);
        }
        if (snapshot.hasError || snapshot.data == null) {
          return const ServerSetupScreen();
        }

        final data = snapshot.data!;
        final isLoggedIn = data['isLoggedIn'] as bool;
        final forceServerSetup = data['forceServerSetup'] as bool;
        final moduleMissingOnResume = data['moduleMissingOnResume'] as bool;

        if (forceServerSetup) return const ServerSetupScreen();

        if (moduleMissingOnResume) {
          if (!_moduleDialogShown) {
            _moduleDialogShown = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) showModuleMissingDialog(context);
            });
          }
          return const ServerSetupScreen();
        }

        return isLoggedIn
            ? Loading(initialIsAdmin: data['isAdmin'] as bool)
            : const ServerSetupScreen();
      },
    );
  }
}
