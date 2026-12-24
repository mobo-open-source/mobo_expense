import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/models/appsession.dart';
import 'package:mobo_expenses/core/services/session_service.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Switch Accounts list draws each account's name and photo from the saved
/// copy. A change made on the backend reached the profile screen on reload but
/// never that copy.
Map<String, dynamic> _account({
  String userId = '2',
  String server = 'https://a.example.com',
  String db = 'prod',
  String name = 'Ada Lovelace',
  String? image = 'AAAA',
}) => {
  'id': userId,
  'userId': userId,
  'name': name,
  'userName': name,
  'username': 'ada',
  'email': 'ada',
  'serverUrl': server,
  'url': server,
  'database': db,
  'imageBase64': image,
};

AppSessionData _session({
  int userId = 2,
  String server = 'https://a.example.com',
  String db = 'prod',
}) => AppSessionData(
  odooSession: OdooSession(
    id: 'sid',
    userId: userId,
    partnerId: 3,
    companyId: 1,
    allowedCompanies: const [],
    userLogin: 'ada',
    userName: 'ada',
    userLang: 'en_US',
    userTz: 'UTC',
    isSystem: false,
    dbName: db,
    serverVersion: '19',
  ),
  password: '',
  serverUrl: server,
  database: db,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = SessionService.instance;

  /// The identity the profile provider hands over for the account it fetched.
  Map<String, dynamic> identity({
    String userId = '2',
    String server = 'https://a.example.com',
    String db = 'prod',
  }) => {'userId': userId, 'serverUrl': server, 'database': db};

  Future<List<Map<String, dynamic>>> persisted() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList('stored_accounts') ?? [])
        .map((j) => Map<String, dynamic>.from(jsonDecode(j)))
        .toList();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    service.resetForTesting();
  });

  group('updateStoredProfile', () {
    test('a name changed on the backend reaches the saved account', () async {
      service.seedStoredAccounts([_account(name: 'Ada Lovelace')]);

      final ok = await service.updateStoredProfile(
        identity(),
        name: 'Ada Byron',
      );

      expect(ok, isTrue);
      expect(service.storedAccounts.single['userName'], 'Ada Byron');
      // Both keys: the list reads `userName`, older records carry `name`.
      expect(service.storedAccounts.single['name'], 'Ada Byron');
    });

    test('and is written to disk, not only held in memory', () async {
      service.seedStoredAccounts([_account()]);

      await service.updateStoredProfile(identity(), name: 'Ada Byron');

      final saved = await persisted();
      expect(saved.single['userName'], 'Ada Byron');
    });

    test('a photo changed on the backend reaches the saved account', () async {
      service.seedStoredAccounts([_account(image: 'AAAA')]);

      await service.updateStoredProfile(
        identity(),
        imageBase64: 'BBBB',
        imageKnown: true,
      );

      expect(service.storedAccounts.single['imageBase64'], 'BBBB');
      expect((await persisted()).single['imageBase64'], 'BBBB');
    });

    test('a photo removed on the backend is removed here too', () async {
      service.seedStoredAccounts([_account(image: 'AAAA')]);

      await service.updateStoredProfile(
        identity(),
        imageBase64: null,
        imageKnown: true,
      );

      expect(service.storedAccounts.single['imageBase64'], isNull);
    });

    test('a photo that was not asked for is left alone', () async {
      // The short fallback read has no image field. Silence is not "removed".
      service.seedStoredAccounts([_account(image: 'AAAA')]);

      await service.updateStoredProfile(identity(), name: 'Ada Byron');

      expect(service.storedAccounts.single['imageBase64'], 'AAAA');
    });

    test('a blank name never replaces a real one', () async {
      service.seedStoredAccounts([_account(name: 'Ada Lovelace')]);

      await service.updateStoredProfile(identity(), name: '   ');
      await service.updateStoredProfile(identity(), name: null);

      expect(service.storedAccounts.single['userName'], 'Ada Lovelace');
    });

    test('changes nothing else about the account', () async {
      final before = _account()
        ..['sessionId'] = 'cookie'
        ..['isCurrent'] = true
        ..['usesTwoFactor'] = true;
      service.seedStoredAccounts([before]);

      await service.updateStoredProfile(
        identity(),
        name: 'Ada Byron',
        imageBase64: 'BBBB',
        imageKnown: true,
      );

      final after = service.storedAccounts.single;
      expect(after['sessionId'], 'cookie');
      expect(after['isCurrent'], true);
      expect(after['usesTwoFactor'], true);
      expect(after['database'], 'prod');
    });

    test('only the account that was fetched is touched', () async {
      // User id 2 exists on every database, so the id alone proves nothing.
      service.seedStoredAccounts([
        _account(userId: '2', server: 'https://a.example.com', db: 'prod'),
        _account(userId: '2', server: 'https://b.example.com', db: 'prod'),
        _account(userId: '2', server: 'https://a.example.com', db: 'dev'),
        _account(userId: '7', server: 'https://a.example.com', db: 'prod'),
      ]);

      await service.updateStoredProfile(
        identity(server: 'https://a.example.com', db: 'prod'),
        name: 'Changed',
      );

      expect(service.storedAccounts.map((a) => a['userName']), [
        'Changed',
        'Ada Lovelace',
        'Ada Lovelace',
        'Ada Lovelace',
      ]);
    });

    test('matches the server regardless of case and trailing slash', () async {
      service.seedStoredAccounts([_account(server: 'https://A.Example.com/')]);

      await service.updateStoredProfile(
        identity(server: 'https://a.example.com'),
        name: 'Ada Byron',
      );

      expect(service.storedAccounts.single['userName'], 'Ada Byron');
    });

    test('an account that is not saved is not added', () async {
      service.seedStoredAccounts([_account(userId: '2')]);

      final ok = await service.updateStoredProfile(
        identity(userId: '99'),
        name: 'Stranger',
      );

      expect(ok, isTrue);
      expect(service.storedAccounts, hasLength(1));
      expect(service.storedAccounts.single['userName'], 'Ada Lovelace');
    });

    test('tells the list to redraw only when something changed', () async {
      service.seedStoredAccounts([_account(name: 'Ada', image: 'AAAA')]);
      var redraws = 0;
      void onRedraw() => redraws++;
      service.addListener(onRedraw);
      addTearDown(() => service.removeListener(onRedraw));

      // Every resume reloads the profile, so this is the common case.
      await service.updateStoredProfile(
        identity(),
        name: 'Ada',
        imageBase64: 'AAAA',
        imageKnown: true,
      );
      expect(redraws, 0, reason: 'nothing changed');
      expect(await persisted(), isEmpty, reason: 'and nothing was written');

      await service.updateStoredProfile(identity(), name: 'Ada Byron');
      expect(redraws, 1);
    });
  });

  group('storeAccount when the server cannot be asked', () {
    // No client exists in a unit test, so the read of name and photo fails —
    // exactly what an offline start does.
    test('keeps the saved name and photo instead of wiping them', () async {
      service.seedStoredAccounts([_account(name: 'Ada Byron', image: 'AAAA')]);

      await service.storeAccount(_session(), '');

      final stored = service.storedAccounts.single;
      expect(stored['userName'], 'Ada Byron', reason: 'was reset to the login');
      expect(stored['imageBase64'], 'AAAA', reason: 'was wiped to nothing');
    });

    test(
      'a first-time account falls back to its login, with no photo',
      () async {
        await service.storeAccount(_session(), '');

        final stored = service.storedAccounts.single;
        expect(stored['userName'], 'ada');
        expect(stored['imageBase64'], isNull);
      },
    );

    test('another account\'s saved profile is not borrowed', () async {
      service.seedStoredAccounts([
        _account(userId: '9', name: 'Someone Else', image: 'ZZZZ'),
      ]);

      await service.storeAccount(_session(userId: 2), '');

      final mine = service.storedAccounts.firstWhere((a) => a['userId'] == '2');
      expect(mine['userName'], 'ada');
      expect(mine['imageBase64'], isNull);
    });
  });
}
