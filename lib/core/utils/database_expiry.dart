import 'dart:async';

import 'package:odoo_rpc/odoo_rpc.dart';

import 'odoo_compat.dart';
import 'odoo_version.dart';

/// Thrown when the database a user is signing in to has an expired
/// subscription. Its own type — not an [OdooException] and not a generic
/// "login failed" — so no catch block can fold it into a wrong-credentials or
/// wrong-database message.
class DatabaseExpiredException implements Exception {
  const DatabaseExpiredException();

  /// The one sentence every screen shows for this refusal.
  static const String message =
      'This database has expired. Please contact your administrator or Odoo '
      'to renew the subscription.';

  @override
  String toString() => message;
}

/// Reads whether an Odoo Enterprise database's subscription has run out.
///
/// Odoo Enterprise's `web_enterprise` adds `expiration_date` to the session
/// info of every internal user on 16 through 20. Community never sends it, so
/// a Community server can never be reported as expired here. Odoo only reveals
/// it to an authenticated user, which is why every caller runs this after the
/// password has been accepted rather than when the database is chosen.
class DatabaseExpiry {
  const DatabaseExpiry._();

  /// How long either read may take. A slow server must not hold a sign-in
  /// hostage over a check that fails open anyway.
  static const Duration readTimeout = Duration(seconds: 10);

  /// The date, or the date and time, `web_enterprise` stores — always UTC:
  /// `2026-10-12` or `2026-10-12 08:30:00`. The web client reads both with
  /// luxon's `fromSQL`.
  static final RegExp _format = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?: (\d{2}):(\d{2}):(\d{2}))?$',
  );

  /// True when [expirationDate] is a date that has passed, by the Odoo web
  /// client's own rule: days left is the time to expiry in days, rounded to the
  /// nearest whole day, and the database is expired at zero or below.
  ///
  /// Anything that is not a parseable date — null, `false` (which is what
  /// `get_param` returns for a parameter that was never set), garbage text —
  /// means "not expired": only a definite answer turns a user away.
  static bool hasExpired(Object? expirationDate, {DateTime? now}) {
    final expiry = _parse(expirationDate);
    if (expiry == null) return false;

    final untilExpiry = expiry.difference((now ?? DateTime.now()).toUtc());
    final daysLeft = untilExpiry.inMicroseconds / Duration.microsecondsPerDay;
    return daysLeft.round() <= 0;
  }

  static DateTime? _parse(Object? value) {
    if (value is! String) return null;
    final match = _format.firstMatch(value.trim());
    if (match == null) return null;

    // A date with no time part is midnight UTC, as the web client reads it.
    final [year, month, day, hour, minute, second] = [
      for (var i = 1; i <= 6; i++) int.parse(match[i] ?? '0'),
    ];

    final parsed = DateTime.utc(year, month, day, hour, minute, second);
    // `DateTime.utc` rolls an impossible date (the 30th of February, hour 25)
    // over into the next month instead of refusing it, which would read a
    // garbled value as a real, different date.
    final rolledOver =
        parsed.year != year ||
        parsed.month != month ||
        parsed.day != day ||
        parsed.hour != hour ||
        parsed.minute != minute ||
        parsed.second != second;
    return rolledOver ? null : parsed;
  }

  /// Whether the database has expired, given the two ways of reading its date.
  ///
  /// The reads are callbacks so a test can stand in for the server. The session
  /// info is tried first: it works for every internal user. The config
  /// parameter is only a fallback for when the session info could not be read
  /// at all, because it is readable by administrators only.
  ///
  /// Fails open. An error, a timeout or an answer of the wrong shape is "not
  /// expired", so a flaky connection never locks a user out of a database that
  /// is fine.
  static Future<bool> check({
    required Future<dynamic> Function() readSessionInfo,
    required Future<dynamic> Function() readParameter,
    Duration timeout = readTimeout,
  }) async {
    try {
      final info = await readSessionInfo().timeout(timeout);
      if (info is Map) return hasExpired(info['expiration_date']);
    } catch (_) {
      // Fall through to the parameter, which does not need the session info.
    }

    try {
      return hasExpired(await readParameter().timeout(timeout));
    } catch (_) {
      return false;
    }
  }

  /// [check] wired to [client], which must already be authenticated.
  static Future<bool> isExpired(OdooClient client) {
    // The server's version comes from the client, not the app's active
    // session: during a sign-in this client is the only thing that knows which
    // release it is talking to.
    final compat = OdooCompat(
      OdooVersion.majorOf(client.sessionId?.serverVersion) ??
          OdooVersion.fallbackMajor,
    );

    return check(
      readSessionInfo: () =>
          client.callRPC('/web/session/get_session_info', 'call', {}),
      readParameter: () => client.callKw({
        'model': 'ir.config_parameter',
        'method': compat.configParameterGetter,
        'args': ['database.expiration_date'],
        'kwargs': {},
      }),
    );
  }
}
