import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/appsession.dart';
import 'odoo_session_manager.dart';
import 'secure_storage_service.dart';
import 'connectivity_service.dart';
import '../utils/odoo_version.dart';
import '../utils/odoo_binary.dart';

class SessionService extends ChangeNotifier {
  static final SessionService instance = SessionService._internal();
  factory SessionService() => instance;
  SessionService._internal();

  AppSessionData? _currentSession;
  bool _isInitialized = false;
  bool _isServerUnreachable = false;
  List<Map<String, dynamic>> _storedAccounts = [];

  @visibleForTesting
  void resetForTesting() {
    _currentSession = null;
    _isInitialized = false;
    _storedAccounts = [];
  }

  @visibleForTesting
  void seedStoredAccounts(List<Map<String, dynamic>> accounts) {
    _storedAccounts = accounts
        .map((a) => Map<String, dynamic>.from(a))
        .toList();
  }

  @visibleForTesting
  Future<void> loadStoredAccountsForTesting() => _loadStoredAccounts();

  @visibleForTesting
  Future<bool> saveStoredAccountsForTesting() => _saveStoredAccountsWithRetry();

  AppSessionData? get currentSession => _currentSession;
  bool get isInitialized => _isInitialized;
  bool get hasValidSession => _currentSession != null;
  bool get isServerUnreachable => _isServerUnreachable;
  List<Map<String, dynamic>> get storedAccounts => _storedAccounts;

  Future<void> initialize() async {
    if (_isInitialized) {
      return;
    }

    OdooSessionManager.setSessionCallbacks(
      onSessionUpdated: (sessionModel) {
        updateSession(sessionModel);
      },
      onSessionCleared: () {
        clearSession();
      },
    );

    _currentSession = await OdooSessionManager.getCurrentSession();
    final saved = await AppSessionData.fromPrefs();
    if (saved != null && _currentSession != null) {
      if (saved.userId != _currentSession!.userId) {
        await OdooSessionManager.forceResetSession();
        _currentSession = null;
      }
    }

    await _loadStoredAccounts();

    await _migratePasswordsToSecureStorage();

    if (_currentSession != null) {
      await _autoStoreCurrentSession();
    }

    _isInitialized = true;

    ConnectivityService.instance.onServerChanged.listen((isReachable) {
      setServerUnreachable(!isReachable);
    });

    notifyListeners();
  }

  void setServerUnreachable(bool unreachable) {
    if (_isServerUnreachable != unreachable) {
      _isServerUnreachable = unreachable;
      notifyListeners();
    }
  }

  Future<void> checkConnectivity() async {
    if (_currentSession == null) return;
    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(
        _currentSession!.serverUrl,
      );
      setServerUnreachable(false);
    } catch (e) {
      setServerUnreachable(true);
    }
  }

  void updateSession(AppSessionData newSession) {
    _currentSession = newSession;
    notifyListeners();
  }

  void clearSession() {
    _currentSession = null;
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      // Taken before they are forgotten: with nothing left on the phone that
      // could reach them, these sessions would otherwise stay live in Odoo.
      final saved = List<Map<String, dynamic>>.of(_storedAccounts);

      await OdooSessionManager.logout();

      await _clearStoredAccountsData();
      for (final account in saved) {
        _destroyStoredSession(account);
      }

      await _clearPasswordCaches();

      clearSession();
    } catch (e, stackTrace) {}
  }

  /// Where an account's session id is kept in secure storage.
  static String _sessionKeyFor(Map<String, dynamic> account) =>
      SecureStorageService.accountSessionIdKey(
        userId: _userIdOf(account),
        serverUrl: account['serverUrl'] ?? account['url'],
        database: account['database'],
      );

  /// Puts each account's session id back from secure storage after the list is
  /// read from SharedPreferences, where it is no longer written.
  ///
  /// A record from an older build still carries its id in the clear; that id is
  /// moved into secure storage here. Returns whether any record needed that, so
  /// the caller rewrites the list without it.
  Future<bool> _restoreSessionIds() async {
    final secure = SecureStorageService.instance;
    var migrated = false;
    for (final account in _storedAccounts) {
      final key = _sessionKeyFor(account);
      final legacy = account['sessionId']?.toString() ?? '';
      if (legacy.isNotEmpty) {
        await secure.writeSessionId(key, legacy);
        migrated = true;
      } else {
        final stored = await secure.readSessionId(key);
        if (stored != null) account['sessionId'] = stored;
      }
    }
    return migrated;
  }

  /// The form of an account that is safe to write to SharedPreferences: the
  /// session id, a bearer credential, is left out of it — both the flat field
  /// and the copy inside the serialised session.
  static Map<String, dynamic> _withoutSessionId(Map<String, dynamic> account) {
    final copy = Map<String, dynamic>.from(account)..remove('sessionId');
    final session = copy['session'];
    if (session is String && session.isNotEmpty) {
      try {
        final decoded = jsonDecode(session);
        if (decoded is Map) {
          copy['session'] = jsonEncode({...decoded, 'id': ''});
        }
      } catch (_) {
        // An unreadable copy cannot be trusted to be free of the id.
        copy.remove('session');
      }
    }
    return copy;
  }

  Future<void> _loadStoredAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> storedAccountsJson =
          prefs.getStringList('stored_accounts') ?? [];

      _storedAccounts = storedAccountsJson
          .map((json) {
            try {
              final decoded = Map<String, dynamic>.from(jsonDecode(json));
              return decoded;
            } catch (e) {
              return null;
            }
          })
          .where((account) => account != null)
          .cast<Map<String, dynamic>>()
          .toList();

      final migrated = await _restoreSessionIds();

      await _cleanupDuplicateAccounts();

      // Rewrites the list without the plaintext ids a build before this one
      // left in it.
      if (migrated) await _saveStoredAccountsWithRetry();

      notifyListeners();
    } catch (e) {
      _storedAccounts = [];
    }
  }

  /// Server URLs are compared ignoring case and trailing slashes. One login
  /// path saves `https://host` and another `https://host/`; read as different
  /// servers, a removal misses its record and the signed-in account is listed
  /// as if it were another one.
  static String _normalizeUrl(Object? url) => (url?.toString() ?? '')
      .trim()
      .replaceAll(RegExp(r'/+$'), '')
      .toLowerCase();

  static String _userIdOf(Map<String, dynamic> a) =>
      (a['userId'] ?? a['id'])?.toString() ?? '';

  /// A record missing any part of its identity (user, server, database) cannot
  /// be told apart from another one.
  static bool _isIdentifiable(Map<String, dynamic> a) =>
      _userIdOf(a).isNotEmpty &&
      (a['database']?.toString() ?? '').isNotEmpty &&
      _normalizeUrl(a['serverUrl'] ?? a['url']).isNotEmpty;

  /// Whether two stored-account records are the same account. An account is
  /// the user *on a server and database*: Odoo hands out user ids per
  /// database, so id 2 — the first admin — exists on every one of them, and
  /// the id alone says nothing about which account is meant. Unidentifiable
  /// records never match: better a no-op than the wrong account.
  static bool sameAccount(Map<String, dynamic> a, Map<String, dynamic> b) {
    if (!_isIdentifiable(a) || !_isIdentifiable(b)) return false;

    return _userIdOf(a) == _userIdOf(b) &&
        a['database'].toString() == b['database'].toString() &&
        _normalizeUrl(a['serverUrl'] ?? a['url']) ==
            _normalizeUrl(b['serverUrl'] ?? b['url']);
  }

  /// Whether [account] is the one the app is signed in to.
  bool isCurrentAccount(Map<String, dynamic> account) {
    final current = _currentSession;
    if (current == null) return false;
    return sameAccount(account, {
      'userId': current.userId,
      'serverUrl': current.serverUrl,
      'database': current.database,
    });
  }

  Future<void> _autoStoreCurrentSession() async {
    if (_currentSession == null) return;

    if (!_storedAccounts.any(isCurrentAccount)) {
      await storeAccount(_currentSession!, '');
    }
  }

  Future<void> _cleanupDuplicateAccounts() async {
    final uniqueAccounts = <String, Map<String, dynamic>>{};

    for (final account in _storedAccounts) {
      final userId = account['userId']?.toString() ?? '';
      final serverUrl = account['serverUrl']?.toString() ?? '';
      final database = account['database']?.toString() ?? '';

      if (userId.isEmpty || serverUrl.isEmpty || database.isEmpty) {
        continue;
      }

      final key = '${userId}_${serverUrl}_$database';

      if (!uniqueAccounts.containsKey(key)) {
        uniqueAccounts[key] = account;
      } else {
        final existing = uniqueAccounts[key]!;
        final currentHasPassword =
            account['password']?.toString().isNotEmpty == true;
        final existingHasPassword =
            existing['password']?.toString().isNotEmpty == true;

        if (currentHasPassword && !existingHasPassword) {
          uniqueAccounts[key] = account;
        }
      }
    }

    final originalCount = _storedAccounts.length;
    _storedAccounts = uniqueAccounts.values.toList();

    if (_storedAccounts.length != originalCount) {
      await _saveStoredAccountsWithRetry();
    }
  }

  /// Brings a saved account's name and photo into line with what the server
  /// now says, leaving everything else about it alone.
  ///
  /// The Switch Accounts list draws from these saved copies, and they were
  /// only rewritten when an account was stored: at sign-in, at app start and
  /// after an edit made in this app. A change made on the backend reached the
  /// profile screen on its next reload but never the saved copy, so the
  /// account kept its old name and picture in the list until a cold start.
  ///
  /// [name] is applied when it is not blank. [imageBase64] is applied only
  /// when [imageKnown] is set, and null then means the account has no photo —
  /// which is different from the read simply not having asked for one.
  ///
  /// Returns true when the saved copy is right afterwards, including when it
  /// already was and when the account is not saved at all. Returns false only
  /// if the change could not be persisted, in which case it is taken back so
  /// memory still agrees with what is on disk.
  Future<bool> updateStoredProfile(
    Map<String, dynamic> account, {
    String? name,
    String? imageBase64,
    bool imageKnown = false,
  }) async {
    final index = _storedAccounts.indexWhere(
      (stored) => sameAccount(stored, account),
    );
    if (index == -1) return true;

    final stored = _storedAccounts[index];
    final updated = Map<String, dynamic>.from(stored);
    var changed = false;

    final newName = name?.trim() ?? '';
    if (newName.isNotEmpty && stored['userName'] != newName) {
      updated['name'] = newName;
      updated['userName'] = newName;
      changed = true;
    }

    if (imageKnown) {
      final newImage = imageBase64?.isNotEmpty == true ? imageBase64 : null;
      if (stored['imageBase64'] != newImage) {
        updated['imageBase64'] = newImage;
        changed = true;
      }
    }

    // Nothing to write, and nothing for the list to redraw. Reloads happen on
    // every resume, so this is the common case.
    if (!changed) return true;

    _storedAccounts[index] = updated;
    if (!await _saveStoredAccountsWithRetry()) {
      final at = _storedAccounts.indexWhere((a) => identical(a, updated));
      if (at != -1) _storedAccounts[at] = stored;
      return false;
    }

    notifyListeners();
    return true;
  }

  Future<void> storeAccount(
    AppSessionData session,
    String password, {
    bool markAsCurrent = true,
  }) async {
    try {
      // What this account was last known as. It is only what stands when the
      // server cannot be asked right now: an offline start used to overwrite a
      // good name and photo with the login and nothing.
      Map<String, dynamic>? saved;
      for (final candidate in _storedAccounts) {
        if (sameAccount(candidate, {
          'userId': session.userId,
          'serverUrl': session.serverUrl,
          'database': session.database,
        })) {
          saved = candidate;
          break;
        }
      }
      final savedName = saved?['userName']?.toString() ?? '';
      final savedImage = saved?['imageBase64']?.toString() ?? '';

      String? imageBase64 = savedImage.isEmpty ? null : savedImage;
      String userDisplayName = savedName.isEmpty
          ? session.userLogin
          : savedName;

      try {
        final client = await OdooSessionManager.getClient();

        if (client != null) {
          final userDetails = await client.callKw({
            'model': 'res.users',
            'method': 'read',
            'args': [
              [session.userId],
              ['name', 'image_1920'],
            ],
            'kwargs': {},
          });

          if (userDetails is List && userDetails.isNotEmpty) {
            final user = userDetails.first as Map;
            final n = user['name'];
            if (n != null && n != false) {
              userDisplayName = n.toString();
            }
            // `toString()` on Odoo 20's `{content, size}` dict stored the
            // dict's text as the avatar. Null here means the server answered
            // and the account has no photo, so a photo removed on the backend
            // is dropped rather than kept from the saved copy.
            imageBase64 = OdooBinary.base64Of(user['image_1920']);
          }
        }
      } catch (e) {}

      final accountData = {
        'id': session.userId.toString(),
        'name': userDisplayName,
        'email': session.userLogin,
        'url': session.serverUrl.trim(),
        'database': session.database,
        'username': session.userLogin,
        'isCurrent': markAsCurrent,
        'lastLogin': DateTime.now().toIso8601String(),
        'imageBase64': imageBase64?.isNotEmpty == true ? imageBase64 : null,

        'userId': session.userId.toString(),
        'userName': userDisplayName,
        'serverUrl': session.serverUrl,
        'sessionId': session.sessionId,

        // Everything below is what lets a later switch-to reconstruct a full
        // OdooSession from this stored record and try the saved cookie
        // directly (see [buildSessionFromStoredAccount]) instead of always
        // re-authenticating with the password — which for a 2FA account means
        // redoing the whole TOTP flow on every switch.
        //
        // The company context also travels with the account, so the first RPCs
        // after a switch are scoped to the account being switched *to* rather
        // than to whatever the previous account had selected.
        'partnerId': session.odooSession.partnerId,
        'companyId': session.odooSession.companyId,
        'selectedCompanyId': session.selectedCompanyId,
        'allowedCompanyIds': session.allowedCompanyIds,
        'userLang': session.odooSession.userLang,
        'userTz': session.odooSession.userTz,
        'isSystem': session.odooSession.isSystem,
        // Stored as the bare major, the same form every login path now saves,
        // so a switch back to this account compares the same value the
        // session itself carries.
        'serverVersion': OdooVersion.normalize(
          session.version ?? session.odooSession.serverVersion,
        ),
        'usesTwoFactor': session.usesTwoFactor,

        // The whole Odoo session, so a switch can restore the live cookie
        // instead of re-authenticating — the only way an account protected by
        // a second factor can be switched to without redoing the TOTP flow.
        'session': jsonEncode(session.odooSession.toJson()),
      };

      if (markAsCurrent) {
        for (var account in _storedAccounts) {
          account['isCurrent'] = false;
        }
      }

      final existingIndex = _storedAccounts.indexWhere(
        (account) =>
            account['id'] == accountData['id'] &&
            account['url'] == accountData['url'] &&
            account['database'] == accountData['database'],
      );

      if (existingIndex != -1) {
        _storedAccounts[existingIndex] = accountData;
      } else {
        _storedAccounts.insert(0, accountData);
      }

      await _saveStoredAccountsWithRetry();

      if (password.isNotEmpty) {
        await _storePasswordWithMultiplePatterns(session, password);
      }

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  /// Rebuilds a full [AppSessionData] from a stored account record, or null
  /// when the record is too old or incomplete to reconstruct one.
  ///
  /// This is what lets a switch skip re-authentication: the saved session
  /// cookie is reinstated directly, and only if the server rejects it (see
  /// [isRestoredSessionLive]) does the caller fall back to a password login.
  AppSessionData? buildSessionFromStoredAccount(
    Map<String, dynamic> account,
    String password,
  ) {
    try {
      final sessionId = account['sessionId']?.toString();
      final userLogin =
          account['username']?.toString() ?? account['userName']?.toString();
      final database = account['database']?.toString();
      final serverUrl = account['serverUrl']?.toString();
      final userId = int.tryParse(account['userId']?.toString() ?? '');

      if (sessionId == null ||
          sessionId.isEmpty ||
          userLogin == null ||
          userLogin.isEmpty ||
          database == null ||
          database.isEmpty ||
          serverUrl == null ||
          serverUrl.isEmpty ||
          userId == null ||
          password.isEmpty) {
        return null;
      }

      final partnerId =
          int.tryParse(account['partnerId']?.toString() ?? '') ?? 0;
      final companyId =
          int.tryParse(account['companyId']?.toString() ?? '') ?? 0;
      final selectedCompanyId = int.tryParse(
        account['selectedCompanyId']?.toString() ?? '',
      );
      final allowedCompanyIds =
          (account['allowedCompanyIds'] as List?)
              ?.map((e) => int.tryParse(e.toString()) ?? -1)
              .where((e) => e > 0)
              .toList() ??
          const <int>[];

      final odooSession =
          _restoreStoredSession(
            account['session'],
            userId: userId,
            database: database,
            sessionId: sessionId,
          ) ??
          OdooSession(
            id: sessionId,
            userId: userId,
            partnerId: partnerId,
            companyId: companyId,
            allowedCompanies: const [],
            userLogin: userLogin,
            userName:
                account['userName']?.toString() ??
                account['name']?.toString() ??
                userLogin,
            userLang: account['userLang']?.toString() ?? 'en_US',
            userTz: account['userTz']?.toString() ?? 'UTC',
            isSystem: account['isSystem'] == true,
            dbName: database,
            serverVersion: OdooVersion.normalize(account['serverVersion']),
          );

      return AppSessionData(
        odooSession: odooSession,
        password: password,
        serverUrl: serverUrl,
        database: database,
        selectedCompanyId: selectedCompanyId,
        allowedCompanyIds: allowedCompanyIds,
        version: OdooVersion.normalize(account['serverVersion']),
        usesTwoFactor: account['usesTwoFactor'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  /// Rebuilds a stored account's [OdooSession] from its saved payload, or null
  /// when the record predates it, cannot be parsed, or names a different
  /// account than the record's own flat fields — an identity guard, so a
  /// corrupted record can never hand back someone else's session.
  static OdooSession? _restoreStoredSession(
    Object? raw, {
    required int userId,
    required String database,
    required String sessionId,
  }) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final restored = OdooSession.fromJson(Map<String, dynamic>.from(decoded));
      if (restored.userId != userId || restored.dbName != database) return null;
      return restored.id == sessionId
          ? restored
          : restored.updateSessionId(sessionId);
    } catch (_) {
      return null;
    }
  }

  /// Cheap RPC probe confirming a restored session cookie is still accepted by
  /// the server, without doing a password login.
  ///
  /// Must be called only after the session under test has been made active
  /// (via [updateSessionDirectly]), since it always probes the *current*
  /// session. Calls `client.callKw` directly rather than a helper that
  /// auto-retries auth failures with a password login — that would silently
  /// redo the re-authentication this probe exists to avoid.
  Future<bool> isRestoredSessionLive(int userId) async {
    try {
      final client = await OdooSessionManager.getClientEnsured();
      final result = await client.callKw({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [userId],
          ['id'],
        ],
        'kwargs': {},
      });
      return result is List && result.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _storePasswordWithMultiplePatterns(
    AppSessionData session,
    String password,
  ) async {
    if (password.isEmpty) return;

    try {
      final secureStorage = SecureStorageService.instance;

      await secureStorage.storePassword(
        'password_${session.userId}_${session.database}',
        password,
      );
      await secureStorage.storePassword(
        'password_${session.userLogin}_${session.database}',
        password,
      );
    } catch (e) {}
  }

  /// The secure-storage keys an account's password is saved under — the ones
  /// [_storePasswordWithMultiplePatterns] writes. Neither carries the server,
  /// so two accounts on same-named databases can share a key.
  static List<String> _passwordKeysFor(Map<String, dynamic> account) {
    final userId = account['id'] ?? account['userId'];
    final username = account['username'] ?? account['email'];
    final database = account['database'];
    return ['password_${userId}_$database', 'password_${username}_$database'];
  }

  Future<String?> retrievePasswordWithMultiplePatterns(
    Map<String, dynamic> accountData,
  ) async {
    try {
      final secureStorage = SecureStorageService.instance;

      for (final key in _passwordKeysFor(accountData)) {
        final password = await secureStorage.getPassword(key);
        if (password != null && password.isNotEmpty) {
          return password;
        }
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Writes the account list, retrying a couple of times. Returns whether it
  /// reached disk, so a caller that must not claim success on a failed write
  /// (a removal) can say so.
  Future<bool> _saveStoredAccountsWithRetry() async {
    int maxRetries = 3;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final secure = SecureStorageService.instance;

        for (final account in _storedAccounts) {
          final id = account['sessionId']?.toString();
          if (id != null && id.isNotEmpty) {
            await secure.writeSessionId(_sessionKeyFor(account), id);
          }
        }

        final updatedAccountsJson = _storedAccounts
            .map((account) => jsonEncode(_withoutSessionId(account)))
            .toList();

        await prefs.setStringList('stored_accounts', updatedAccountsJson);

        return true;
      } catch (e) {
        if (attempt < maxRetries) {
          await Future.delayed(Duration(milliseconds: 100 * attempt));
        }
      }
    }
    return false;
  }

  /// Removes [account] from the saved accounts and forgets its password.
  ///
  /// The account is found by identity (user, server and database), never by a
  /// position: the list can shift while a confirmation dialog is open, and an
  /// index taken before that lands on a different account afterwards. Returns
  /// true once the account is no longer saved — including when it was already
  /// gone — and false if it could not be identified or the removal could not
  /// be persisted, in which case nothing has changed.
  Future<bool> removeAccount(Map<String, dynamic> account) async {
    if (!_isIdentifiable(account)) return false;

    final index = _storedAccounts.indexWhere(
      (stored) => sameAccount(stored, account),
    );
    if (index == -1) return true;

    final removed = _storedAccounts.removeAt(index);

    if (!await _saveStoredAccountsWithRetry()) {
      // Memory has to agree with disk, which still lists the account.
      _storedAccounts.insert(index.clamp(0, _storedAccounts.length), removed);
      return false;
    }

    notifyListeners();
    await _forgetPasswordsOf(removed);
    await _forgetSessionIdOf(removed);
    if (removed['sessionId']?.toString() != _currentSession?.sessionId) {
      _destroyStoredSession(removed);
    }
    return true;
  }

  /// Deletes a removed account's session id from secure storage. Left alone
  /// when another saved account resolves to the same key.
  Future<void> _forgetSessionIdOf(Map<String, dynamic> removed) async {
    try {
      final key = _sessionKeyFor(removed);
      if (_storedAccounts.any((a) => _sessionKeyFor(a) == key)) return;
      await SecureStorageService.instance.deleteSessionId(key);
    } catch (_) {}
  }

  /// Ends a saved account's session on its Odoo server, without waiting.
  void _destroyStoredSession(Map<String, dynamic> account) {
    final id = account['sessionId']?.toString();
    final url = (account['serverUrl'] ?? account['url'])?.toString();
    if (id == null || id.isEmpty || url == null || url.isEmpty) return;
    unawaited(OdooSessionManager.destroyServerSession(url, id));
  }

  /// Deletes the saved passwords of an account that has just been removed.
  ///
  /// Keys are shared between accounts on same-named databases (see
  /// [_passwordKeysFor]), so one that a remaining account — or the signed-in
  /// one — still resolves to is left alone: deleting it would log that account
  /// out of its saved credentials.
  Future<void> _forgetPasswordsOf(Map<String, dynamic> removed) async {
    try {
      final stillNeeded = <String>{
        for (final stored in _storedAccounts) ..._passwordKeysFor(stored),
        if (_currentSession != null)
          ..._passwordKeysFor({
            'id': _currentSession!.userId,
            'username': _currentSession!.userLogin,
            'database': _currentSession!.database,
          }),
      };

      for (final key in _passwordKeysFor(removed)) {
        if (stillNeeded.contains(key)) continue;
        await SecureStorageService.instance.deletePassword(key);
      }
    } catch (_) {
      /// Best effort: the account is already gone from the list, which is
      /// what the user asked for.
    }
  }

  Future<bool> updateSessionDirectly(AppSessionData newSession) async {
    try {
      _currentSession = newSession;

      await OdooSessionManager.updateSession(newSession);

      notifyListeners();

      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> switchToAccount(AppSessionData newSession) async {
    try {
      await OdooSessionManager.forceResetSession();

      await newSession.saveToPrefs();
      await OdooSessionManager.updateSession(newSession);

      _currentSession = newSession;
      notifyListeners();

      return true;
    } catch (e) {
      return false;
    }
  }

  Future<void> updateAccountCredentials(
    String username,
    String password,
  ) async {
    if (_currentSession != null) {
      await _storePasswordWithMultiplePatterns(_currentSession!, password);
    }
  }

  Future<void> _clearStoredAccountsData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final account in _storedAccounts) {
        await SecureStorageService.instance.deleteSessionId(
          _sessionKeyFor(account),
        );
      }
      await prefs.remove('stored_accounts');
      _storedAccounts = [];
    } catch (e) {}
  }

  Future<void> _clearPasswordCaches() async {
    try {
      await SecureStorageService.instance.clearAll();
    } catch (e) {}
  }

  Future<void> _migratePasswordsToSecureStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (prefs.getBool('passwords_migrated') == true) {
        return;
      }

      final secureStorage = SecureStorageService.instance;
      int migratedCount = 0;

      final allKeys = prefs.getKeys();
      for (final key in allKeys) {
        if (key.startsWith('password_')) {
          final password = prefs.getString(key);
          if (password != null && password.isNotEmpty) {
            await secureStorage.storePassword(key, password);
            await prefs.remove(key);
            migratedCount++;
          }
        }
      }

      await prefs.setBool('passwords_migrated', true);
    } catch (e) {}
  }
}
