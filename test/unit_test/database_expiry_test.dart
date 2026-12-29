import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/utils/database_expiry.dart';
import 'package:mobo_expenses/features/login/utils/auth_failure.dart';
import 'package:odoo_rpc/odoo_rpc.dart';

/// Stands in for an authenticated client, recording what it was asked and
/// answering from [answers] by RPC path.
class _FakeClient extends OdooClient {
  _FakeClient(this.answers, {String? version})
    : super(
        'https://odoo.example.com',
        sessionId: version == null
            ? null
            : OdooSession(
                id: 'sid',
                userId: 2,
                partnerId: 3,
                companyId: 1,
                allowedCompanies: const [],
                userLogin: 'admin',
                userName: 'Admin',
                userLang: 'en_US',
                userTz: 'UTC',
                isSystem: true,
                dbName: 'prod',
                serverVersion: version,
              ),
      );

  final Map<String, Future<dynamic> Function(dynamic params)> answers;
  final List<String> paths = [];
  final List<dynamic> sent = [];

  @override
  Future<dynamic> callRPC(path, funcName, params) {
    paths.add(path as String);
    sent.add(params);
    final answer = answers[path];
    if (answer == null) throw StateError('no answer for $path');
    return answer(params);
  }
}

void main() {
  // A fixed "now" so every case below is about the dates, not the clock.
  final now = DateTime.utc(2026, 10, 12, 12);

  group('hasExpired', () {
    test('a date in the past is expired', () {
      expect(DatabaseExpiry.hasExpired('2026-10-01', now: now), isTrue);
      expect(DatabaseExpiry.hasExpired('2024-01-31', now: now), isTrue);
    });

    test('a date well in the future is not expired', () {
      expect(DatabaseExpiry.hasExpired('2026-11-30', now: now), isFalse);
      expect(DatabaseExpiry.hasExpired('2027-10-12', now: now), isFalse);
    });

    test('today is expired: a bare date means midnight UTC', () {
      // 2026-10-12 00:00 is twelve hours behind `now`, and every later moment
      // that day is further behind, never ahead.
      expect(DatabaseExpiry.hasExpired('2026-10-12', now: now), isTrue);
      expect(
        DatabaseExpiry.hasExpired(
          '2026-10-12',
          now: DateTime.utc(2026, 10, 12),
        ),
        isTrue,
      );
      expect(
        DatabaseExpiry.hasExpired(
          '2026-10-12',
          now: DateTime.utc(2026, 10, 12, 23, 59, 59),
        ),
        isTrue,
      );
    });

    test('tomorrow at midnight is half a day away, which rounds up to one', () {
      // Odoo's web client rounds days left to the nearest whole day, so 0.5
      // is a day, not zero: the database is still usable.
      expect(DatabaseExpiry.hasExpired('2026-10-13', now: now), isFalse);
    });

    test('the half-day boundary falls between 12:00:00 and 12:00:01', () {
      const expiry = '2026-10-13 00:00:00';
      // 0.5 days left, and just over: rounds to 1.
      expect(
        DatabaseExpiry.hasExpired(expiry, now: DateTime.utc(2026, 10, 12, 12)),
        isFalse,
      );
      expect(
        DatabaseExpiry.hasExpired(
          expiry,
          now: DateTime.utc(2026, 10, 12, 11, 59, 59),
        ),
        isFalse,
      );
      // A second under half a day left: rounds to 0, which is expired.
      expect(
        DatabaseExpiry.hasExpired(
          expiry,
          now: DateTime.utc(2026, 10, 12, 12, 0, 1),
        ),
        isTrue,
      );
    });

    test('a datetime is compared on its time part, not only its date', () {
      // 2.25 days left rounds to 2, so not expired.
      expect(
        DatabaseExpiry.hasExpired('2026-10-14 18:00:00', now: now),
        isFalse,
      );
      // Later the same day, but under half a day away: expired.
      expect(
        DatabaseExpiry.hasExpired('2026-10-12 23:59:59', now: now),
        isTrue,
      );
      // A datetime already behind `now` on the same day.
      expect(
        DatabaseExpiry.hasExpired('2026-10-12 08:30:00', now: now),
        isTrue,
      );
    });

    test('the stored value is read as UTC whatever the device zone is', () {
      // A local-time `now` is converted, so the answer does not move with the
      // phone's timezone.
      final localNow = DateTime.utc(2026, 10, 12, 12).toLocal();
      expect(DatabaseExpiry.hasExpired('2026-10-13', now: localNow), isFalse);
      expect(DatabaseExpiry.hasExpired('2026-10-12', now: localNow), isTrue);
    });

    test('null is not expired', () {
      expect(DatabaseExpiry.hasExpired(null, now: now), isFalse);
    });

    test('false is not expired — what get_param returns when never set', () {
      expect(DatabaseExpiry.hasExpired(false, now: now), isFalse);
    });

    test('anything that is not a parseable date is not expired', () {
      for (final garbage in <Object>[
        '',
        '   ',
        'soon',
        'false',
        'None',
        '2026',
        '12/10/2026',
        '2026-10',
        '2026-10-12T08:30:00',
        '2026-13-01',
        '2026-02-30',
        '2026-10-12 25:00:00',
        '2026-10-12 08:30',
        '0000-00-00',
        12345,
        true,
        <String, dynamic>{},
        <String>['2020-01-01'],
      ]) {
        expect(
          DatabaseExpiry.hasExpired(garbage, now: now),
          isFalse,
          reason: 'treated "$garbage" as expired',
        );
      }
    });

    test('surrounding whitespace is ignored', () {
      expect(DatabaseExpiry.hasExpired(' 2020-01-01 ', now: now), isTrue);
    });

    test('without a clock it reads the real one', () {
      expect(DatabaseExpiry.hasExpired('2000-01-01'), isTrue);
      expect(DatabaseExpiry.hasExpired('2999-01-01'), isFalse);
    });
  });

  group('check', () {
    const short = Duration(milliseconds: 20);
    late int parameterReads;

    Future<dynamic> Function() parameter(Object? answer) => () async {
      parameterReads++;
      return answer;
    };

    Future<dynamic> Function() sessionInfo(Object? expirationDate) =>
        () async => {'uid': 2, 'expiration_date': expirationDate};

    setUp(() => parameterReads = 0);

    test('session info says expired', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: sessionInfo('2020-01-01 00:00:00'),
        readParameter: parameter('2999-01-01'),
      );
      expect(expired, isTrue);
      expect(parameterReads, 0, reason: 'the session info already answered');
    });

    test('session info says not expired', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: sessionInfo('2999-01-01 00:00:00'),
        readParameter: parameter('2020-01-01'),
      );
      expect(expired, isFalse);
      expect(parameterReads, 0);
    });

    test('a Community server sends no date and is never expired', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () async => {'uid': 2},
        readParameter: parameter('2020-01-01'),
      );
      expect(expired, isFalse);
      expect(parameterReads, 0, reason: 'a readable map is the answer');
    });

    test('a date that is false is not expired', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: sessionInfo(false),
        readParameter: parameter('2020-01-01'),
      );
      expect(expired, isFalse);
    });

    test('session info that throws falls back to the parameter', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () async => throw Exception('403'),
        readParameter: parameter('2020-01-01 00:00:00'),
      );
      expect(expired, isTrue);
      expect(parameterReads, 1);
    });

    test('session info that throws, and a parameter that is fine', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () async => throw Exception('403'),
        readParameter: parameter('2999-01-01'),
      );
      expect(expired, isFalse);
    });

    test('a read that throws synchronously is handled too', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () => throw StateError('not even a future'),
        readParameter: parameter('2020-01-01'),
      );
      expect(expired, isTrue);
    });

    test('session info that times out falls back to the parameter', () async {
      final neverAnswers = Completer<dynamic>();
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () => neverAnswers.future,
        readParameter: parameter('2020-01-01'),
        timeout: short,
      );
      expect(expired, isTrue);
      expect(parameterReads, 1);
    });

    test(
      'session info that is not a map falls back to the parameter',
      () async {
        for (final notAMap in <Object?>[
          null,
          'oops',
          42,
          false,
          <int>[1],
        ]) {
          parameterReads = 0;
          final expired = await DatabaseExpiry.check(
            readSessionInfo: () async => notAMap,
            readParameter: parameter('2020-01-01'),
          );
          expect(expired, isTrue, reason: 'did not fall back for $notAMap');
          expect(parameterReads, 1);
        }
      },
    );

    test('a parameter that also fails is not expired', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () async => throw Exception('session info down'),
        readParameter: () async => throw Exception('403 not an admin'),
      );
      expect(expired, isFalse);
    });

    test('a parameter that times out is not expired', () async {
      final neverAnswers = Completer<dynamic>();
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () async => null,
        readParameter: () => neverAnswers.future,
        timeout: short,
      );
      expect(expired, isFalse);
    });

    test('both reads timing out is not expired, and does not hang', () async {
      final never = Completer<dynamic>();
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () => never.future,
        readParameter: () => never.future,
        timeout: short,
      );
      expect(expired, isFalse);
    });

    test('a parameter that is unset (false) is not expired', () async {
      final expired = await DatabaseExpiry.check(
        readSessionInfo: () async => null,
        readParameter: parameter(false),
      );
      expect(expired, isFalse);
    });

    test('each read gets ten seconds by default', () {
      expect(DatabaseExpiry.readTimeout, const Duration(seconds: 10));
    });
  });

  group('isExpired reads through the client', () {
    const sessionInfoPath = '/web/session/get_session_info';
    const callKwPath = '/web/dataset/call_kw';

    test(
      'asks get_session_info first and stops there when it answers',
      () async {
        final client = _FakeClient({
          sessionInfoPath: (_) async => {'expiration_date': '2020-01-01'},
        }, version: '19');

        expect(await DatabaseExpiry.isExpired(client), isTrue);
        expect(client.paths, [sessionInfoPath]);
      },
    );

    test('reads the parameter with get_param on 19', () async {
      final client = _FakeClient({
        sessionInfoPath: (_) async => throw Exception('down'),
        callKwPath: (_) async => '2020-01-01 00:00:00',
      }, version: '19');

      expect(await DatabaseExpiry.isExpired(client), isTrue);
      final call = client.sent.last as Map;
      expect(call['model'], 'ir.config_parameter');
      expect(call['method'], 'get_param');
      expect(call['args'], ['database.expiration_date']);
    });

    test(
      'reads it with get_str on 20, where get_param no longer exists',
      () async {
        final client = _FakeClient({
          sessionInfoPath: (_) async => throw Exception('down'),
          callKwPath: (_) async => '2020-01-01 00:00:00',
        }, version: '20');

        expect(await DatabaseExpiry.isExpired(client), isTrue);
        expect((client.sent.last as Map)['method'], 'get_str');
      },
    );

    test('an unknown server version uses get_param', () async {
      final client = _FakeClient({
        sessionInfoPath: (_) async => throw Exception('down'),
        callKwPath: (_) async => false,
      });

      expect(await DatabaseExpiry.isExpired(client), isFalse);
      expect((client.sent.last as Map)['method'], 'get_param');
    });

    test('a client that cannot answer at all is not expired', () async {
      final client = _FakeClient({
        sessionInfoPath: (_) async => throw Exception('down'),
        callKwPath: (_) async => throw Exception('also down'),
      }, version: '20');

      expect(await DatabaseExpiry.isExpired(client), isFalse);
    });
  });

  group('DatabaseExpiredException', () {
    test('says what to do about it', () {
      expect(
        DatabaseExpiredException.message,
        'This database has expired. Please contact your administrator or '
        'Odoo to renew the subscription.',
      );
    });

    test('toString is the message itself, with no type prefix', () {
      expect(
        const DatabaseExpiredException().toString(),
        DatabaseExpiredException.message,
      );
    });

    test('can be const', () {
      expect(
        identical(
          const DatabaseExpiredException(),
          const DatabaseExpiredException(),
        ),
        isTrue,
      );
    });
  });

  group('classifyAuthFailure', () {
    test('the exception is databaseExpired', () {
      expect(
        classifyAuthFailure(const DatabaseExpiredException()),
        AuthFailure.databaseExpired,
      );
    });

    test('and is not mistaken for a wrong database', () {
      // The message contains "database", which the text matching below the
      // type check reads as a wrong-database error.
      expect(
        DatabaseExpiredException.message.toLowerCase(),
        contains('database'),
      );
      expect(
        classifyAuthFailure(const DatabaseExpiredException()),
        isNot(AuthFailure.server),
      );
      // The same words in a plain exception are still a wrong database.
      expect(
        classifyAuthFailure(Exception('invalid database')),
        AuthFailure.server,
      );
    });

    test('its message is the one every screen shows', () {
      expect(
        authFailureMessage(const DatabaseExpiredException()),
        DatabaseExpiredException.message,
      );
      expect(
        authFailureMessage(
          const DatabaseExpiredException(),
          fallback: 'Failed to add account.',
        ),
        DatabaseExpiredException.message,
      );
    });
  });
}
