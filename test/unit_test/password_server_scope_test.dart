import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/models/appsession.dart';
import 'package:mobo_expenses/core/services/password_key_migration.dart';
import 'package:mobo_expenses/core/services/secure_storage_service.dart';
import 'package:mobo_expenses/core/services/session_service.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _a = 'https://a.example.com';
const _b = 'https://b.example.com';

Map<String, dynamic> _account(String server, {String login = 'admin'}) => {
  'id': '2',
  'userId': '2',
  'username': login,
  'serverUrl': server,
  'database': 'prod',
};

AppSessionData _session(String server, String password) => AppSessionData(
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
  password: password,
  serverUrl: server,
  database: 'prod',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = SessionService.instance;
  final secure = SecureStorageService.instance;
  const storage = FlutterSecureStorage();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    service.resetForTesting();
  });

  /// What a build with unscoped keys left behind.
  void oldInstall(
    List<Map<String, dynamic>> accounts,
    Map<String, String> secrets, {
    Map<String, Object> prefs = const {},
  }) {
    SharedPreferences.setMockInitialValues({
      'stored_accounts': accounts.map(jsonEncode).toList(),
      'passwords_migrated': true,
      ...prefs,
    });
    FlutterSecureStorage.setMockInitialValues(Map.of(secrets));
  }

  Future<String?> passwordOf(Map<String, dynamic> account) =>
      service.retrievePasswordWithMultiplePatterns(account);

  test('two servers keep separate passwords', () async {
    await service.storeAccount(_session(_a, ''), 'a-pw');
    await service.storeAccount(_session(_b, ''), 'b-pw');

    expect(await passwordOf(_account(_a)), 'a-pw');
    expect(await passwordOf(_account(_b)), 'b-pw');
  });

  test('the signed-in password is not read for another server', () async {
    await _session(_a, 'a-pw').saveToPrefs();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('serverUrl', _b);

    expect((await AppSessionData.fromPrefs())!.password, isEmpty);
  });

  test('one spelling of a server is as good as another', () async {
    await service.storeAccount(_session(_a, ''), 'a-pw');

    expect(await passwordOf(_account('A.Example.com/')), 'a-pw');
  });

  group('migration', () {
    test('moves a password that only one server can claim', () async {
      oldInstall(
        [_account(_a)],
        {'password_2_prod': 'a-pw', 'password_admin_prod': 'a-pw'},
      );

      expect(await passwordOf(_account(_a)), 'a-pw');
      expect(
        (await storage.readAll()).keys,
        isNot(contains(startsWith('password_'))),
      );
    });

    test('drops a password that two servers share', () async {
      oldInstall(
        [_account(_a), _account(_b)],
        {'password_2_prod': 'b-pw', 'password_admin_prod': 'b-pw'},
      );

      expect(await passwordOf(_account(_a)), isNull);
      expect(await passwordOf(_account(_b)), isNull);
      expect(await storage.readAll(), isEmpty);
    });

    test('uses the login key when only the user id is shared', () async {
      final a = _account(_a, login: 'ann');
      final b = _account(_b, login: 'bob');
      oldInstall(
        [a, b],
        {
          'password_2_prod': 'bob-pw',
          'password_ann_prod': 'ann-pw',
          'password_bob_prod': 'bob-pw',
        },
      );

      expect(await passwordOf(a), 'ann-pw');
      expect(await passwordOf(b), 'bob-pw');
    });

    test('drops keys that disagree, one having been overwritten', () async {
      // Server B's account was removed; the key it overwrote stayed.
      oldInstall(
        [_account(_a, login: 'ann')],
        {'password_2_prod': 'bob-pw', 'password_ann_prod': 'ann-pw'},
      );

      expect(await passwordOf(_account(_a, login: 'ann')), isNull);
    });

    test('keeps the signed-in password', () async {
      oldInstall(
        [],
        {
          'session_password_username_admin': 'a-pw',
          'session_password_2': 'a-pw',
          SecureStorageService.currentSessionIdKey: 'sid',
        },
        prefs: {
          'isLoggedIn': true,
          'userId': 2,
          'userLogin': 'admin',
          'serverUrl': _a,
          'database': 'prod',
        },
      );

      expect((await AppSessionData.fromPrefs())!.password, 'a-pw');
      expect(await secure.getPassword('session_password_2'), isNull);
    });

    test('signing in elsewhere first does not misfile the password', () async {
      oldInstall(
        [],
        {'session_password_username_admin': 'a-pw'},
        prefs: {
          'isLoggedIn': true,
          'userId': 2,
          'userLogin': 'admin',
          'serverUrl': _a,
          'database': 'prod',
        },
      );

      await _session(_b, 'b-pw').saveToPrefs();
      await PasswordKeyMigration.ensureMigrated();

      expect((await AppSessionData.fromPrefs())!.password, 'b-pw');
    });
  });

  test('a saved session can be restored without a password', () {
    final account = _account(_a)..['sessionId'] = 'sid';

    expect(service.buildSessionFromStoredAccount(account, ''), isNotNull);
  });
}
