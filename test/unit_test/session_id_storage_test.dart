import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/models/appsession.dart';
import 'package:mobo_expenses/core/services/secure_storage_service.dart';
import 'package:mobo_expenses/core/services/session_service.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An Odoo session id is a bearer credential — whoever holds it is signed in
/// as that user — so it belongs in the Keystore / Keychain, not in
/// SharedPreferences, which is a plain file.
const _secret = 'SECRET-SESSION-ID-123';

Map<String, dynamic> _account({String sessionId = _secret}) => {
  'id': '2',
  'userId': '2',
  'username': 'admin',
  'email': 'admin',
  'userName': 'Admin',
  'serverUrl': 'https://a.example.com',
  'url': 'https://a.example.com',
  'database': 'prod',
  'sessionId': sessionId,
  // The whole session, serialised, with the id inside it.
  'session': jsonEncode({
    'id': sessionId,
    'userId': 2,
    'partnerId': 3,
    'companyId': 1,
    'allowedCompanies': [],
    'userLogin': 'admin',
    'userName': 'Admin',
    'userLang': 'en_US',
    'userTz': 'UTC',
    'isSystem': true,
    'dbName': 'prod',
    'serverVersion': '19',
  }),
};

AppSessionData _appSession() => AppSessionData(
  odooSession: OdooSession(
    id: _secret,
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
    serverVersion: '19',
  ),
  password: 'pw',
  serverUrl: 'https://a.example.com',
  database: 'prod',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = SessionService.instance;
  const storage = FlutterSecureStorage();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    service.resetForTesting();
  });

  Future<List<String>> prefsAccounts() async =>
      (await SharedPreferences.getInstance()).getStringList(
        'stored_accounts',
      ) ??
      [];

  group('signed-in session', () {
    test('is kept in secure storage, not SharedPreferences', () async {
      await _appSession().saveToPrefs();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('sessionId'), isNull);
      expect(
        prefs.getKeys().any((k) => '${prefs.get(k)}'.contains(_secret)),
        isFalse,
        reason: 'the id must not appear in any preference value',
      );
      expect(
        await storage.read(key: SecureStorageService.currentSessionIdKey),
        _secret,
      );
    });

    test('is read back from secure storage', () async {
      await _appSession().saveToPrefs();

      final restored = await AppSessionData.fromPrefs();

      expect(restored, isNotNull);
      expect(restored!.sessionId, _secret);
    });

    test('an id left in SharedPreferences by an older build is moved', () async {
      await _appSession().saveToPrefs();
      // What the previous build left behind: the id in the clear, none secure.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('sessionId', 'LEGACY-ID');
      await storage.delete(key: SecureStorageService.currentSessionIdKey);

      final restored = await AppSessionData.fromPrefs();

      expect(restored!.sessionId, 'LEGACY-ID');
      expect(prefs.getString('sessionId'), isNull);
      expect(
        await storage.read(key: SecureStorageService.currentSessionIdKey),
        'LEGACY-ID',
      );
    });

    test('without any id the user is signed out, not crashed', () async {
      await _appSession().saveToPrefs();
      await storage.delete(key: SecureStorageService.currentSessionIdKey);

      expect(await AppSessionData.fromPrefs(), isNull);
    });
  });

  group('saved accounts', () {
    test('are written without the id, flat or inside the session', () async {
      service.seedStoredAccounts([_account()]);

      expect(await service.saveStoredAccountsForTesting(), isTrue);

      final raw = await prefsAccounts();
      expect(raw, hasLength(1));
      expect(raw.single, isNot(contains(_secret)));
      final saved = jsonDecode(raw.single) as Map<String, dynamic>;
      expect(saved.containsKey('sessionId'), isFalse);
      // The rest of the record, including the session, is still there.
      expect(saved['username'], 'admin');
      expect(jsonDecode(saved['session'] as String)['userId'], 2);
    });

    test('the id comes back from secure storage when the list loads', () async {
      service.seedStoredAccounts([_account()]);
      await service.saveStoredAccountsForTesting();
      service.resetForTesting();

      await service.loadStoredAccountsForTesting();

      expect(service.storedAccounts.single['sessionId'], _secret);
    });

    test('a restored session carries the real id', () async {
      service.seedStoredAccounts([_account()]);
      await service.saveStoredAccountsForTesting();
      service.resetForTesting();
      await service.loadStoredAccountsForTesting();

      final session = service.buildSessionFromStoredAccount(
        service.storedAccounts.single,
        'pw',
      );

      expect(session, isNotNull);
      expect(session!.sessionId, _secret);
    });

    test('a list written by an older build is migrated and cleaned', () async {
      SharedPreferences.setMockInitialValues({
        'stored_accounts': [jsonEncode(_account())],
      });

      await service.loadStoredAccountsForTesting();

      expect(service.storedAccounts.single['sessionId'], _secret);
      final raw = await prefsAccounts();
      expect(raw.single, isNot(contains(_secret)));
      final all = await storage.readAll();
      expect(all.values, contains(_secret));
    });

    test('removing an account deletes its id from secure storage', () async {
      service.seedStoredAccounts([_account()]);
      await service.saveStoredAccountsForTesting();
      expect((await storage.readAll()).values, contains(_secret));

      expect(await service.removeAccount(_account()), isTrue);

      expect((await storage.readAll()).values, isNot(contains(_secret)));
    });

    test('two accounts with the same user id keep separate ids', () async {
      final a = _account(sessionId: 'ID-A');
      final b = _account(sessionId: 'ID-B')
        ..['serverUrl'] = 'https://b.example.com'
        ..['url'] = 'https://b.example.com';
      service.seedStoredAccounts([a, b]);
      await service.saveStoredAccountsForTesting();
      service.resetForTesting();

      await service.loadStoredAccountsForTesting();

      final ids = {
        for (final acc in service.storedAccounts)
          acc['serverUrl']: acc['sessionId'],
      };
      expect(ids['https://a.example.com'], 'ID-A');
      expect(ids['https://b.example.com'], 'ID-B');
    });
  });
}
