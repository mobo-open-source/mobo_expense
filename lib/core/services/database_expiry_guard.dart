import 'package:flutter/foundation.dart';

import '../constants/keys/global_keys.dart';
import '../routing/app_routes.dart';
import '../utils/database_expiry.dart';
import 'expense_access_service.dart';
import 'odoo_session_manager.dart';

/// Signs the user out when the database they are using expires mid-session.
///
/// A session that was valid at sign-in can outlive its subscription. App start
/// catches that on a cold launch; this catches it when the app returns to the
/// foreground after sitting in the background for days.
class DatabaseExpiryGuard {
  const DatabaseExpiryGuard._();

  /// The shortest gap between two checks. A resume fires repeatedly around
  /// permission dialogs and the camera, and each check is a server round trip.
  static const Duration minInterval = Duration(seconds: 30);

  static bool _running = false;
  static DateTime? _lastCheck;

  /// Whether the signed-in account's database has expired. Replaceable so a
  /// test needs no server.
  @visibleForTesting
  static Future<bool> Function() readExpired = _readExpired;

  /// What happens once it has. Replaceable so a test needs no navigator.
  @visibleForTesting
  static Future<void> Function() onExpired = _signOut;

  /// The clock the throttle reads. Replaceable so a test can pass the interval
  /// without waiting it out.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  /// Puts the guard back to its initial state, hooks included.
  @visibleForTesting
  static void reset() {
    _running = false;
    _lastCheck = null;
    readExpired = _readExpired;
    onExpired = _signOut;
    now = DateTime.now;
  }

  /// Checks the signed-in account's database and signs it out if it has
  /// expired. Never throws, and never signs anyone out because a read failed:
  /// only a definite "expired" from the server does.
  ///
  /// Skipped when a check is already running, or when one started less than
  /// [minInterval] ago — unless [ignoreRecentCheck] is set. A check that is
  /// already running is skipped regardless.
  static Future<void> enforce({bool ignoreRecentCheck = false}) async {
    if (_running) return;

    final started = now();
    final last = _lastCheck;
    if (!ignoreRecentCheck &&
        last != null &&
        started.difference(last) < minInterval) {
      return;
    }

    // Claimed before the first await, so two resumes in the same frame cannot
    // both get past the checks above.
    _running = true;
    try {
      if (!await OdooSessionManager.isSessionValid()) return;

      // Stamped before the read rather than after it, so a server that is
      // down is asked once per interval instead of on every resume.
      _lastCheck = started;

      if (await readExpired()) await onExpired();
    } catch (_) {
      // An unreadable answer is not an expired database.
    } finally {
      _running = false;
    }
  }

  static Future<bool> _readExpired() async {
    final client = await OdooSessionManager.getClientEnsured();
    return DatabaseExpiry.isExpired(client);
  }

  static Future<void> _signOut() async {
    // Only the account in use: `logout` clears the active session and leaves
    // every other saved account alone, so the user can switch to one of those
    // from the screen they land on.
    await OdooSessionManager.logout();

    // Shown by the server-setup screen once its first frame is up, which is
    // the same hand-off the access check uses when it signs a user out.
    ExpenseAccessService.setPendingSignOutMessage(
      DatabaseExpiredException.message,
    );
    navigatorKey.currentState?.pushNamedAndRemoveUntil(
      AppRoutes.serverSetup,
      (route) => false,
    );
  }
}
