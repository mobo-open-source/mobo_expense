import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/services/secure_storage_service.dart';
import 'package:mobo_expenses/core/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _account({
  required String userId,
  String server = 'https://a.example.com',
  String db = 'prod',
  String login = 'admin',
  String name = 'Admin',
}) => {
  'id': userId,
  'userId': userId,
  'userName': name,
  'username': login,
  'email': login,
  'serverUrl': server,
  'url': server,
  'database': db,
};

List<String> _keys(Map<String, dynamic> a) =>
    SecureStorageService.accountPasswordKeys(
      userId: a['userId'],
      login: a['username'],
      serverUrl: a['serverUrl'],
      database: a['database'],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = SessionService.instance;
  final secure = SecureStorageService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    service.resetForTesting();
  });

  Future<List<Map<String, dynamic>>> persisted() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList('stored_accounts') ?? [])
        .map((j) => Map<String, dynamic>.from(jsonDecode(j)))
        .toList();
  }

  group('removeAccount', () {
    test(
      'removes only the account on that server, not another with the same user id',
      () async {
        // Odoo user ids are per database, so id 2 exists on every server.
        final onA = _account(
          userId: '2',
          server: 'https://a.example.com',
          db: 'prod',
        );
        final onB = _account(
          userId: '2',
          server: 'https://b.example.com',
          db: 'prod',
        );
        final onADev = _account(
          userId: '2',
          server: 'https://a.example.com',
          db: 'dev',
        );
        service.seedStoredAccounts([onA, onB, onADev]);

        expect(await service.removeAccount(onB), isTrue);

        expect(
          service.storedAccounts.map((a) => a['serverUrl'] + a['database']),
          ['https://a.example.comprod', 'https://a.example.comdev'],
        );
        expect((await persisted()), hasLength(2));
      },
    );

    test(
      'is not thrown off by the list shifting before the removal runs',
      () async {
        final first = _account(userId: '5', db: 'one', login: 'x');
        final target = _account(userId: '6', db: 'two', login: 'y');
        service.seedStoredAccounts([first, target]);

        // Something inserts at the front while a confirmation dialog is open.
        service.storedAccounts.insert(
          0,
          _account(userId: '7', db: 'three', login: 'z'),
        );

        expect(await service.removeAccount(target), isTrue);
        expect(service.storedAccounts.map((a) => a['userId']), ['7', '5']);
      },
    );

    test('matches a server regardless of case and trailing slash', () async {
      service.seedStoredAccounts([
        _account(userId: '4', server: 'https://A.Example.com/'),
      ]);
      expect(
        await service.removeAccount(
          _account(userId: '4', server: 'https://a.example.com'),
        ),
        isTrue,
      );
      expect(service.storedAccounts, isEmpty);
    });

    test(
      'an account that is already gone counts as removed; an unidentifiable one does not',
      () async {
        service.seedStoredAccounts([_account(userId: '1')]);
        expect(await service.removeAccount(_account(userId: '99')), isTrue);
        expect(service.storedAccounts, hasLength(1));

        expect(await service.removeAccount({'userName': 'ghost'}), isFalse);
        expect(
          await service.removeAccount({'userId': '1', 'database': 'prod'}),
          isFalse,
        );
        expect(service.storedAccounts, hasLength(1));
      },
    );

    test('forgets the saved password of the removed account', () async {
      final a = _account(userId: '3', login: 'jane');
      final b = _account(
        userId: '3',
        server: 'https://b.example.com',
        login: 'jane',
      );
      service.seedStoredAccounts([a, b]);
      for (final key in _keys(a)) {
        await secure.storePassword(key, 'a-pw');
      }
      for (final key in _keys(b)) {
        await secure.storePassword(key, 'b-pw');
      }

      await service.removeAccount(a);

      for (final key in _keys(a)) {
        expect(await secure.getPassword(key), isNull);
      }
      for (final key in _keys(b)) {
        expect(await secure.getPassword(key), 'b-pw');
      }
    });

    test('notifies listeners once the account is gone', () async {
      final a = _account(userId: '8');
      service.seedStoredAccounts([a]);
      var notified = 0;
      void listener() => notified++;
      service.addListener(listener);

      await service.removeAccount(a);
      service.removeListener(listener);

      expect(notified, 1);
    });
  });
}
