import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/password_key_migration.dart';
import '../services/secure_storage_service.dart';
import '../utils/odoo_version.dart';

/// Extended session model with app-specific metadata
class AppSessionData {
  final OdooSession odooSession;
  final String password;
  final String serverUrl;
  final String database;
  final DateTime? expiresAt;
  final int? selectedCompanyId;
  final List<int> allowedCompanyIds;
  final bool isStockUser;
  final String? version;

  /// True when signing this account in required a second factor.
  ///
  /// Odoo will not hand back a usable session for such an account from the
  /// password alone, so a session carrying this flag must never be "refreshed"
  /// by replaying the password — expiry has to route back through the TOTP
  /// screen instead.
  final bool usesTwoFactor;

  const AppSessionData({
    required this.odooSession,
    required this.password,
    required this.serverUrl,
    required this.database,
    this.expiresAt,
    this.selectedCompanyId,
    this.allowedCompanyIds = const [],
    this.isStockUser = false,
    this.version,
    this.usesTwoFactor = false,
  });

  bool get isExpired =>
      expiresAt != null ? DateTime.now().isAfter(expiresAt!) : false;

  /// The server's major Odoo version, or null when this session was restored
  /// without one. Reads [version] first and falls back to the session's own
  /// `serverVersion`, because the two are written by different login paths.
  int? get odooMajorVersion =>
      OdooVersion.majorOf(version) ??
      OdooVersion.majorOf(odooSession.serverVersion);

  /// True when this session's server is Odoo [major] or newer.
  bool isOdooAtLeast(int major) {
    final current = odooMajorVersion;
    return current != null && current >= major;
  }

  String get userLogin => odooSession.userLogin;
  int get userId => odooSession.userId;
  String get sessionId => odooSession.id;
  int get companyId => selectedCompanyId ?? odooSession.companyId;

  AppSessionData copyWith({
    OdooSession? odooSession,
    String? password,
    String? serverUrl,
    String? database,
    DateTime? expiresAt,
    int? selectedCompanyId,
    List<int>? allowedCompanyIds,
    bool? isStockUser,
    String? version,
    bool? usesTwoFactor,
  }) {
    return AppSessionData(
      odooSession: odooSession ?? this.odooSession,
      password: password ?? this.password,
      serverUrl: serverUrl ?? this.serverUrl,
      database: database ?? this.database,
      expiresAt: expiresAt ?? this.expiresAt,
      selectedCompanyId: selectedCompanyId ?? this.selectedCompanyId,
      allowedCompanyIds: allowedCompanyIds ?? this.allowedCompanyIds,
      isStockUser: isStockUser ?? this.isStockUser,
      version: version ?? this.version,
      usesTwoFactor: usesTwoFactor ?? this.usesTwoFactor,
    );
  }

  Future<void> saveToPrefs() async {
    // Before the signed-in identity below is replaced: the migration reads it
    // to tell whose the old session password is.
    await PasswordKeyMigration.ensureMigrated();
    final prefs = await SharedPreferences.getInstance();
    // The session id is a bearer credential, so it goes to secure storage; any
    // copy an older build left in SharedPreferences is removed.
    await SecureStorageService.instance.writeSessionId(
      SecureStorageService.currentSessionIdKey,
      odooSession.id,
    );
    await prefs.remove('sessionId');
    await prefs.setString('userLogin', odooSession.userLogin);
    await prefs.setString('database', database);
    await prefs.setString('serverUrl', serverUrl);
    await prefs.setInt('userId', odooSession.userId);
    await prefs.setBool('isStockUser', isStockUser);
    await prefs.setBool('usesTwoFactor', usesTwoFactor);
    // Normalised, and never `version.toString()` on a null: that persisted
    // the literal string "null", which then failed every version comparison
    // in the app as if the server had no version at all.
    await prefs.setString(
      'version',
      OdooVersion.normalize(version ?? odooSession.serverVersion),
    );

    if (expiresAt != null) {
      await prefs.setString('expiresAt', expiresAt!.toIso8601String());
    } else {
      await prefs.remove('expiresAt');
    }

    if (selectedCompanyId != null) {
      await prefs.setInt('selected_company_id', selectedCompanyId!);
    } else {
      await prefs.remove('selected_company_id');
    }

    await prefs.setStringList(
      'selected_allowed_company_ids',
      allowedCompanyIds.map((e) => e.toString()).toList(),
    );
    await prefs.setBool('isLoggedIn', true);

    /// Store password in secure storage
    for (final key in SecureStorageService.sessionPasswordKeys(
      userId: odooSession.userId,
      login: odooSession.userLogin,
      serverUrl: serverUrl,
      database: database,
    )) {
      await SecureStorageService.instance.storePassword(key, password);
    }
  }

  /// The signed-in account's session id from secure storage. A build before
  /// this one kept it in SharedPreferences; that copy is moved across once and
  /// deleted, so an update does not sign anyone out.
  static Future<String?> _readSessionId(SharedPreferences prefs) async {
    final secure = SecureStorageService.instance;
    final stored = await secure.readSessionId(
      SecureStorageService.currentSessionIdKey,
    );
    if (stored != null) return stored;

    final legacy = prefs.getString('sessionId');
    if (legacy == null || legacy.isEmpty) return null;
    await secure.writeSessionId(
      SecureStorageService.currentSessionIdKey,
      legacy,
    );
    await prefs.remove('sessionId');
    return legacy;
  }

  static Future<AppSessionData?> fromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isLoggedIn = prefs.getBool('isLoggedIn') ?? false;
      if (!isLoggedIn) return null;

      final sessionId = await _readSessionId(prefs);
      final userLogin = prefs.getString('userLogin');
      final database = prefs.getString('database');
      String? serverUrl = prefs.getString('serverUrl');
      final userId = prefs.getInt('userId');
      final isStockUser = prefs.getBool('isStockUser') ?? false;
      final usesTwoFactor = prefs.getBool('usesTwoFactor') ?? false;
      // Normalised on the way out too, so records written by an older build
      // of this app ("19.0", "saas~18.4", or "null") still compare correctly.
      final version = OdooVersion.normalize(prefs.getString('version'));
      if ([sessionId, userLogin, database, serverUrl, userId].contains(null)) {
        return null;
      }

      serverUrl = serverUrl!.trim();
      if (!serverUrl.startsWith('http://') &&
          !serverUrl.startsWith('https://')) {
        serverUrl = 'https://$serverUrl';
      }

      /// Load password from secure storage. None is not a sign-out: the
      /// session id is what keeps the user signed in.
      await PasswordKeyMigration.ensureMigrated();
      var password = '';
      for (final key in SecureStorageService.sessionPasswordKeys(
        userId: userId,
        login: userLogin,
        serverUrl: serverUrl,
        database: database,
      )) {
        password = await SecureStorageService.instance.getPassword(key) ?? '';
        if (password.isNotEmpty) break;
      }

      DateTime? expiresAt;
      final expiresAtStr = prefs.getString('expiresAt');
      if (expiresAtStr != null && expiresAtStr.isNotEmpty) {
        try {
          expiresAt = DateTime.parse(expiresAtStr);
        } catch (_) {}
      }

      int? companyId;
      if (prefs.containsKey('selected_company_id')) {
        companyId = prefs.getInt('selected_company_id');
      }

      final allowedRaw =
          prefs.getStringList('selected_allowed_company_ids') ?? const [];
      final allowed = allowedRaw
          .map((e) => int.tryParse(e) ?? -1)
          .where((e) => e > 0)
          .toList();

      final odooSession = OdooSession(
        id: sessionId!,
        userId: userId!,
        partnerId: 0,
        companyId: companyId ?? 0,
        allowedCompanies: [],
        userLogin: userLogin!,
        userName: '',
        userLang: 'en_US',
        userTz: 'UTC',
        isSystem: false,
        dbName: database!,
        serverVersion: version,
      );

      return AppSessionData(
        odooSession: odooSession,
        password: password,
        serverUrl: serverUrl,
        database: database,
        expiresAt: expiresAt,
        selectedCompanyId: companyId,
        allowedCompanyIds: allowed,
        isStockUser: isStockUser,
        version: version,
        usesTwoFactor: usesTwoFactor,
      );
    } catch (e) {
      return null;
    }
  }
}
