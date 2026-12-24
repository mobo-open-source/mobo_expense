import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/services/database_expiry_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int reads;
  late int signOuts;
  late DateTime clock;

  /// "Signed in" is the `isLoggedIn` flag the session manager keeps in
  /// preferences — the same one `OdooSessionManager.isSessionValid` reads.
  void signIn() => SharedPreferences.setMockInitialValues({'isLoggedIn': true});
  void signOut() => SharedPreferences.setMockInitialValues({});

  setUp(() {
    signIn();
    DatabaseExpiryGuard.reset();
    reads = 0;
    signOuts = 0;
    clock = DateTime.utc(2026, 10, 12, 9);

    DatabaseExpiryGuard.now = () => clock;
    DatabaseExpiryGuard.readExpired = () async {
      reads++;
      return false;
    };
    DatabaseExpiryGuard.onExpired = () async => signOuts++;
  });

  tearDown(DatabaseExpiryGuard.reset);

  test('does nothing when nobody is signed in', () async {
    signOut();

    await DatabaseExpiryGuard.enforce();

    expect(
      reads,
      0,
      reason: 'no server is asked about an account that is gone',
    );
    expect(signOuts, 0);
  });

  test('a signed-out call does not use up the throttle', () async {
    signOut();
    await DatabaseExpiryGuard.enforce();

    signIn();
    await DatabaseExpiryGuard.enforce();

    expect(reads, 1);
  });

  test('does not sign out when the database has not expired', () async {
    await DatabaseExpiryGuard.enforce();

    expect(reads, 1);
    expect(signOuts, 0);
  });

  test('signs out when the database has expired', () async {
    DatabaseExpiryGuard.readExpired = () async {
      reads++;
      return true;
    };

    await DatabaseExpiryGuard.enforce();

    expect(reads, 1);
    expect(signOuts, 1);
  });

  group('throttle', () {
    test('a second resume inside 30 seconds does not check again', () async {
      await DatabaseExpiryGuard.enforce();
      clock = clock.add(const Duration(seconds: 29));
      await DatabaseExpiryGuard.enforce();

      expect(reads, 1);
    });

    test('a resume 30 seconds later checks again', () async {
      await DatabaseExpiryGuard.enforce();
      clock = clock.add(const Duration(seconds: 30));
      await DatabaseExpiryGuard.enforce();

      expect(reads, 2);
    });

    test('ignoreRecentCheck checks again straight away', () async {
      await DatabaseExpiryGuard.enforce();
      await DatabaseExpiryGuard.enforce(ignoreRecentCheck: true);

      expect(reads, 2);
    });

    test('an expired database is still caught after the throttle', () async {
      await DatabaseExpiryGuard.enforce();

      // It expires while the app is in the background.
      DatabaseExpiryGuard.readExpired = () async {
        reads++;
        return true;
      };
      clock = clock.add(const Duration(minutes: 5));
      await DatabaseExpiryGuard.enforce();

      expect(signOuts, 1);
    });

    test('the interval is 30 seconds', () {
      expect(DatabaseExpiryGuard.minInterval, const Duration(seconds: 30));
    });
  });

  group('overlap', () {
    test('a check already running is not started a second time', () async {
      final answer = Completer<bool>();
      final reachedServer = Completer<void>();
      DatabaseExpiryGuard.readExpired = () {
        reads++;
        if (!reachedServer.isCompleted) reachedServer.complete();
        return answer.future;
      };

      final first = DatabaseExpiryGuard.enforce();
      // Resumes arrive in bursts: all of these land while the first is still
      // on its way to, or waiting on, the server.
      final second = DatabaseExpiryGuard.enforce();
      final third = DatabaseExpiryGuard.enforce(ignoreRecentCheck: true);
      clock = clock.add(const Duration(minutes: 5));
      final fourth = DatabaseExpiryGuard.enforce();

      await Future.wait([second, third, fourth]);
      await reachedServer.future;
      // Long enough for any call that was wrongly let through to get there.
      await pumpEventQueue();
      expect(reads, 1, reason: 'only the first call reached the server');

      answer.complete(true);
      await first;

      expect(reads, 1);
      expect(signOuts, 1, reason: 'one expiry is one sign-out');
    });

    test('once it finishes, the next check can run', () async {
      final answer = Completer<bool>();
      DatabaseExpiryGuard.readExpired = () {
        reads++;
        return answer.future;
      };

      final first = DatabaseExpiryGuard.enforce();
      answer.complete(false);
      await first;

      await DatabaseExpiryGuard.enforce(ignoreRecentCheck: true);

      expect(reads, 2);
    });
  });

  group('a read that fails', () {
    test('does not sign out, and does not throw', () async {
      DatabaseExpiryGuard.readExpired = () async {
        reads++;
        throw Exception('connection reset');
      };

      await expectLater(DatabaseExpiryGuard.enforce(), completes);

      expect(reads, 1);
      expect(signOuts, 0);
    });

    test('a synchronous throw is handled too', () async {
      DatabaseExpiryGuard.readExpired = () {
        reads++;
        throw StateError('no session');
      };

      await expectLater(DatabaseExpiryGuard.enforce(), completes);
      expect(signOuts, 0);
    });

    test('is asked again no sooner than a successful read would be', () async {
      DatabaseExpiryGuard.readExpired = () async {
        reads++;
        throw Exception('server down');
      };

      await DatabaseExpiryGuard.enforce();
      await DatabaseExpiryGuard.enforce();

      expect(reads, 1, reason: 'a down server is asked once per interval');
    });

    test('leaves the guard free to run again', () async {
      DatabaseExpiryGuard.readExpired = () async {
        reads++;
        throw Exception('timeout');
      };
      await DatabaseExpiryGuard.enforce();

      DatabaseExpiryGuard.readExpired = () async {
        reads++;
        return true;
      };
      await DatabaseExpiryGuard.enforce(ignoreRecentCheck: true);

      expect(reads, 2);
      expect(signOuts, 1);
    });

    test('a sign-out that throws does not escape', () async {
      DatabaseExpiryGuard.readExpired = () async => true;
      DatabaseExpiryGuard.onExpired = () async => throw Exception('storage');

      await expectLater(DatabaseExpiryGuard.enforce(), completes);
    });
  });

  test('reset puts the throttle and the hooks back', () async {
    await DatabaseExpiryGuard.enforce();
    expect(reads, 1);

    DatabaseExpiryGuard.reset();
    DatabaseExpiryGuard.now = () => clock;
    DatabaseExpiryGuard.readExpired = () async {
      reads++;
      return false;
    };
    await DatabaseExpiryGuard.enforce();

    expect(reads, 2, reason: 'reset cleared the recent-check stamp');
  });
}
