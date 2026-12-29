import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/database_service.dart';
import '../../../core/services/odoo_server_database.dart';
import '../../../core/network/odoo_http_client.dart';
import '../../../core/services/expense_access_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/database_expiry.dart';
import '../../../core/utils/odoo_version.dart';
import '../utils/auth_failure.dart';

enum LoginResult {
  success,
  twoFactorRequired,
  invalidCredentials,
  networkError,
  moduleMissing,
  accessDenied,

  /// The password was accepted, but the database's subscription has expired.
  /// Nothing was saved, and the account itself is fine.
  databaseExpired,
}

class LoginProvider with ChangeNotifier {
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  bool urlCheck = false;
  bool disableFields = false;
  String? database;
  String? errorMessage;

  /// Why the last login attempt was refused, when it was refused for a reason
  /// the credentials screen shows as a blocking dialog rather than inline text.
  AccessDenial? accessDenial;
  bool isLoading = false;
  bool isLoadingDatabases = false;

  /// The server hides its database list (`list_db = False`) but settles on one
  /// database itself (`db_name` / `dbfilter`). The name is read at sign-in.
  bool serverPicksDatabase = false;

  /// The server hides its list and picks none; [database] is the one last
  /// signed into on it from this device.
  bool usesRememberedDatabase = false;

  /// Whether the database is settled without the user choosing one, so the
  /// database field stays hidden.
  bool get databaseSettled => serverPicksDatabase || usesRememberedDatabase;
  List<String> dropdownItems = [];
  OdooClient? client;
  bool obscurePassword = true;
  List<String> _previousUrls = [];
  List<String> get previousUrls => _previousUrls;
  final Map<String, String> _serverDatabaseMap = {};
  final DatabaseService _databaseService = DatabaseService();

  /// Maps server URL to last used database
  bool _disposed = false;
  String _selectedProtocol = 'https://';
  String get selectedProtocol => _selectedProtocol;
  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  final TextEditingController urlController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  LoginProvider() {
    _loadSavedCredentials();
  }

  /// Try to find a saved database for the current URL, handling protocol differences
  String? _resolveSavedDatabaseForUrl(String fullUrl) {
    /// Exact match first
    if (_serverDatabaseMap.containsKey(fullUrl)) {
      return _serverDatabaseMap[fullUrl];
    }

    /// Try alternate protocol (http <-> https)
    String alt;
    if (fullUrl.startsWith('https://')) {
      alt = 'http://${fullUrl.substring(8)}';
    } else if (fullUrl.startsWith('http://')) {
      alt = 'https://${fullUrl.substring(7)}';
    } else {
      /// If somehow no protocol, check both
      alt = 'https://$fullUrl';
      if (_serverDatabaseMap.containsKey(alt)) return _serverDatabaseMap[alt];
      alt = 'http://$fullUrl';
      if (_serverDatabaseMap.containsKey(alt)) return _serverDatabaseMap[alt];
      return null;
    }
    if (_serverDatabaseMap.containsKey(alt)) {
      return _serverDatabaseMap[alt];
    }

    /// Normalize trailing slash differences
    String stripSlash(String u) =>
        u.endsWith('/') ? u.substring(0, u.length - 1) : u;
    final noSlash = stripSlash(fullUrl);
    if (_serverDatabaseMap.containsKey(noSlash)) {
      return _serverDatabaseMap[noSlash];
    }
    final altNoSlash = stripSlash(alt);
    if (_serverDatabaseMap.containsKey(altNoSlash)) {
      return _serverDatabaseMap[altNoSlash];
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    urlController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void togglePasswordVisibility() {
    obscurePassword = !obscurePassword;
    notifyListeners();
  }

  /// Drives the submit button's spinner and locks the form while a sign-in or
  /// add-account attempt is in flight.
  ///
  /// [login] manages these two flags itself; the add-account path runs outside
  /// it and would otherwise leave the button looking idle for the whole
  /// network round trip.
  /// Puts [message] in the sign-in screens' error line.
  void showError(String message) {
    errorMessage = message;
    _safeNotifyListeners();
  }

  void setBusy(bool busy) {
    isLoading = busy;
    disableFields = busy;
    _safeNotifyListeners();
  }

  void setProtocol(String protocol) {
    _selectedProtocol = protocol;
    notifyListeners();
  }

  /// Persist a full server URL (including protocol) into history immediately
  Future<void> seedUrlToHistory(String fullUrl) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (fullUrl.isEmpty) return;
      List<String> urls = prefs.getStringList('previous_server_urls') ?? [];

      /// Normalize trailing slash
      String u = fullUrl.endsWith('/')
          ? fullUrl.substring(0, fullUrl.length - 1)
          : fullUrl;

      /// Move to front if already exists
      urls.removeWhere((e) => e == u);
      urls.insert(0, u);
      if (urls.length > 10) {
        urls = urls.take(10).toList();
      }
      await prefs.setStringList('previous_server_urls', urls);
      _previousUrls = urls;
      _safeNotifyListeners();
    } catch (_) {}
  }

  Future<void> _loadSavedCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      /// 1) Start with any explicitly saved history from previous logins
      final historyUrls = prefs.getStringList('previous_server_urls') ?? [];

      /// We'll maintain insertion order and uniqueness
      final Set<String> orderedUnique = <String>{};

      /// Helper to add if non-empty and normalized
      String _normalize(String url) {
        String u = url.trim();
        if (u.isEmpty) return u;

        /// Ensure protocol prefix for consistency in display/saving
        if (!u.startsWith('http://') && !u.startsWith('https://')) {
          u = '$_selectedProtocol$u';
        }
        if (u.endsWith('/')) u = u.substring(0, u.length - 1);
        return u;
      }

      void addUrl(String? url) {
        if (url == null) return;
        final normalized = _normalize(url);
        if (normalized.isEmpty) return;
        orderedUnique.add(normalized);
      }

      /// 2) Last used server info (persists across logout) - prefer to show first
      try {
        final lastFromPrefs = prefs.getString('lastServerUrl');

        /// If missing in prefs directly, also try through manager API
        if (lastFromPrefs != null && lastFromPrefs.isNotEmpty) {
          addUrl(lastFromPrefs);
        } else {
          final lastViaMgr = await OdooSessionManager.getLastServerUrl();
          addUrl(lastViaMgr);
        }
      } catch (_) {}

      /// 3) Add current session server (if any)
      try {
        final current = await OdooSessionManager.getCurrentSession();
        addUrl(current?.serverUrl);
      } catch (_) {}

      /// 4) Add any stored account URLs from SessionService (initialized in AppEntry)
      try {
        final accounts = SessionService.instance.storedAccounts;
        for (final acc in accounts) {
          /// Try multiple possible keys to be robust
          addUrl(acc['url']?.toString());
          addUrl(acc['serverUrl']?.toString());
        }
      } catch (_) {}

      /// 5) Finally, append historyUrls (keeps their order, deduped by set)
      for (final u in historyUrls) {
        addUrl(u);
      }

      _previousUrls = orderedUnique.toList();

      /// Load server-database mappings
      /// 4.a) Preferred: consolidated JSON map
      try {
        final rawMap = prefs.getString('server_db_map');
        if (rawMap != null && rawMap.isNotEmpty) {
          final Map<String, dynamic> decoded = Map<String, dynamic>.from(
            jsonDecode(rawMap),
          );
          decoded.forEach((k, v) {
            if (v is String && v.isNotEmpty) {
              _serverDatabaseMap[k] = v;
            }
          });
        }
      } catch (_) {}

      /// 4.b) Backward-compat: scan individual keys if any
      try {
        final mappingKeys = prefs.getKeys().where(
          (key) => key.startsWith('server_db_'),
        );
        for (final key in mappingKeys) {
          final serverUrl = key.substring(10);

          /// Remove 'server_db_' prefix
          final dbName = prefs.getString(key);
          if (dbName != null) {
            _serverDatabaseMap[serverUrl] = dbName;
          }
        }
      } catch (_) {}

      /// Also seed mapping from lastServerUrl/lastDatabase if present
      final lastServer = prefs.getString('lastServerUrl');
      final lastDb = prefs.getString('lastDatabase');
      if ((lastServer != null && lastServer.isNotEmpty) &&
          (lastDb != null && lastDb.isNotEmpty)) {
        _serverDatabaseMap[lastServer] = lastDb;
      }

      if (_previousUrls.isNotEmpty && urlController.text.isEmpty) {
        final fullUrl = _previousUrls.first;

        _selectedProtocol = extractProtocol(fullUrl);
        urlController.text = extractDomain(fullUrl);

        Future.microtask(() {
          if (isValidUrl(urlController.text)) {
            fetchDatabaseList();
          }
        });
      }

      _isInitialized = true;
      _safeNotifyListeners();
    } catch (e) {
      _isInitialized = true;
      _safeNotifyListeners();
    }
  }

  Future<void> _saveCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fullUrl = getFullUrl();

      /// Save server URL to history
      List<String> urls = prefs.getStringList('previous_server_urls') ?? [];
      if (fullUrl.isNotEmpty && !urls.contains(fullUrl)) {
        urls.insert(0, fullUrl);
        if (urls.length > 10) {
          urls = urls.take(10).toList();
        }
        await prefs.setStringList('previous_server_urls', urls);
        _previousUrls = urls;
      }

      /// Save server-database mapping
      if (fullUrl.isNotEmpty && database != null && database!.isNotEmpty) {
        /// Backward-compat per-key storage
        await prefs.setString('server_db_$fullUrl', database!);
        _serverDatabaseMap[fullUrl] = database!;

        /// Consolidated JSON map for reliable retrieval
        try {
          final existing = prefs.getString('server_db_map');
          final Map<String, dynamic> map =
              existing != null && existing.isNotEmpty
              ? Map<String, dynamic>.from(jsonDecode(existing))
              : <String, dynamic>{};
          map[fullUrl] = database!;
          await prefs.setString('server_db_map', jsonEncode(map));
        } catch (_) {}
      }
    } catch (e) {}
  }

  String _normalizeUrl(String url) {
    String normalizedUrl = url.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = '$_selectedProtocol$normalizedUrl';
    }
    if (normalizedUrl.endsWith('/')) {
      normalizedUrl = normalizedUrl.substring(0, normalizedUrl.length - 1);
    }
    return normalizedUrl;
  }

  String getFullUrl() {
    final url = urlController.text.trim();
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    return '$_selectedProtocol$url';
  }

  String extractProtocol(String fullUrl) {
    if (fullUrl.startsWith('https://')) return 'https://';
    if (fullUrl.startsWith('http://')) return 'http://';
    return _selectedProtocol;
  }

  String extractDomain(String fullUrl) {
    if (fullUrl.startsWith('https://')) return fullUrl.substring(8);
    if (fullUrl.startsWith('http://')) return fullUrl.substring(7);
    return fullUrl;
  }

  void setUrlFromFullUrl(String fullUrl) {
    final protocol = extractProtocol(fullUrl);
    final domain = extractDomain(fullUrl);
    _selectedProtocol = protocol;
    urlController.text = domain;
  }

  void clearForm() {
    urlController.clear();
    emailController.clear();
    passwordController.clear();
    database = null;
    dropdownItems.clear();
    urlCheck = false;
    errorMessage = null;
    isLoading = false;
    isLoadingDatabases = false;
    disableFields = false;
    notifyListeners();
  }

  Future<void> fetchDatabaseList() async {
    if (urlController.text.trim().isEmpty) {
      _resetDatabaseState();
      errorMessage = 'Please enter a server URL first.';
      _safeNotifyListeners();
      return;
    }

    if (!isValidUrl(urlController.text.trim())) {
      _resetDatabaseState();
      errorMessage = 'Please enter a valid server URL.';
      _safeNotifyListeners();
      return;
    }

    /// Preserve the current selection while reloading
    final String? previousSelection = usesRememberedDatabase ? null : database;
    if (usesRememberedDatabase) database = null;
    serverPicksDatabase = false;
    usesRememberedDatabase = false;

    isLoadingDatabases = true;
    urlCheck = false;
    errorMessage = null;

    /// Do not nullify the current database here; keep it until new list arrives
    dropdownItems.clear();
    _safeNotifyListeners();

    try {
      final baseUrl = _normalizeUrl(urlController.text);

      final dbList = await Future.any([
        _databaseService.fetchDatabaseList(baseUrl),
        Future.delayed(const Duration(seconds: 15)).then(
          (_) => throw TimeoutException(
            'Request timed out',
            const Duration(seconds: 15),
          ),
        ),
      ]);

      if (dbList.isEmpty) {
        errorMessage = 'No databases found on this server.';
        urlCheck = false;
      } else {
        final uniqueDbList = dbList.toSet().toList();
        uniqueDbList.sort((a, b) => a.toString().compareTo(b.toString()));
        dropdownItems = uniqueDbList.map((e) => e.toString()).toList();
        urlCheck = true;

        /// Persist the validated URL to history immediately so suggestions work before the first login
        try {
          final prefs = await SharedPreferences.getInstance();
          final fullUrl = getFullUrl();
          if (fullUrl.isNotEmpty) {
            List<String> urls =
                prefs.getStringList('previous_server_urls') ?? [];
            if (!urls.contains(fullUrl)) {
              urls.insert(0, fullUrl);
              if (urls.length > 10) {
                urls = urls.take(10).toList();
              }
              await prefs.setStringList('previous_server_urls', urls);
              _previousUrls = urls;
            }
          }
        } catch (_) {}

        /// Smart database selection logic:
        /// 1. Check if there's a saved database for this server URL
        final fullUrl = getFullUrl();
        final savedDatabase = _resolveSavedDatabaseForUrl(fullUrl);

        if (savedDatabase != null && dropdownItems.contains(savedDatabase)) {
          /// Auto-select the previously used database for this server
          database = savedDatabase;
        } else if (previousSelection != null &&
            dropdownItems.contains(previousSelection)) {
          /// Restore previous selection if still available
          database = previousSelection;
        } else {
          /// 2. Fallback: check lastServerUrl/lastDatabase from prefs via manager
          try {
            final lastUrl = await OdooSessionManager.getLastServerUrl();
            final lastDb = await OdooSessionManager.getLastDatabase();

            String normalize(String u) {
              String x = u.trim();
              if (x.endsWith('/')) x = x.substring(0, x.length - 1);
              return x;
            }

            bool urlsMatch(String? a, String? b) {
              if (a == null || b == null) return false;
              final A = normalize(a);
              final B = normalize(b);

              /// Compare ignoring protocol
              String stripProto(String s) =>
                  s.replaceFirst(RegExp('^https?://'), '');
              return stripProto(A) == stripProto(B);
            }

            if (lastUrl != null &&
                lastDb != null &&
                dropdownItems.contains(lastDb) &&
                urlsMatch(lastUrl, fullUrl)) {
              database = lastDb;
            }
          } catch (_) {}

          /// 3. As a final fallback, default to first database
          if (database == null && uniqueDbList.isNotEmpty) {
            database = uniqueDbList.first.toString();
          }
        }
      }
    } on HandshakeException catch (e) {
      // An https:// URL pointed at a server that only speaks http fails here,
      // so the message has to name the fix rather than blaming the database.
      final msg = e.toString().toLowerCase();
      errorMessage =
          (msg.contains('tls') ||
              msg.contains('ssl') ||
              msg.contains('handshake'))
          ? 'SSL/TLS handshake failed. The server may not support HTTPS. '
                'Try switching to HTTP instead of HTTPS.'
          : 'Secure connection failed. Try using HTTP instead of HTTPS, '
                'or contact your administrator.';
      _resetDatabaseState();
    } on SocketException catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('network is unreachable') ||
          msg.contains('no route to host')) {
        errorMessage =
            'No internet connection. Please check your network settings and try again.';
      } else if (msg.contains('connection refused')) {
        errorMessage =
            'Connection refused. Please verify the server URL and port are correct, '
            'and that the server is running.';
      } else if (msg.contains('connection timed out') ||
          msg.contains('timed out')) {
        errorMessage =
            'Connection timed out. The server may be slow or unreachable. Please try again.';
      } else if (msg.contains('host lookup failed') ||
          msg.contains('failed host lookup')) {
        errorMessage =
            'Server not found. Please check the server URL for typos and verify your DNS settings.';
      } else if (msg.contains('ssl') ||
          msg.contains('certificate') ||
          msg.contains('tls')) {
        errorMessage =
            'SSL certificate error. Try switching from HTTPS to HTTP, '
            'or contact your administrator about the server certificate.';
      } else {
        errorMessage =
            'Network error. Please check your internet connection and server URL.';
      }
      _resetDatabaseState();
    } on TimeoutException catch (_) {
      errorMessage =
          'Connection timed out. The server may be slow or unreachable. '
          'Try switching between HTTP and HTTPS, then try again.';
      _resetDatabaseState();
    } on TlsException {
      errorMessage =
          'TLS/SSL error. The server certificate may be invalid or the server '
          'does not support HTTPS. Try switching to HTTP.';
      _resetDatabaseState();
    } on OdooException catch (e) {
      errorMessage = _formatOdooError(e);
      _resetDatabaseState();
    } on DatabaseListingDisabledException catch (e) {
      // The genuine "listing turned off server-side" case. Before giving up,
      // settle the database without a list: the server's own, else the one
      // last signed into on it from this device.
      _resetDatabaseState();
      final baseUrl = _normalizeUrl(urlController.text);
      if (await OdooServerDatabase.serverPicksDatabase(baseUrl)) {
        serverPicksDatabase = true;
        urlCheck = true;
        await _rememberServerUrl();
      } else {
        final remembered = await OdooServerDatabase.rememberedDatabase(baseUrl);
        if (remembered != null) {
          usesRememberedDatabase = true;
          database = remembered;
          urlCheck = true;
          await _rememberServerUrl();
        } else {
          errorMessage = e.message;
        }
      }
    } on FormatException catch (e) {
      // The raw exception is often the server's own HTML error page, doctype
      // and all, so it never reaches the user directly.
      final msg = e.toString().toLowerCase();
      errorMessage =
          (msg.contains('html') ||
              msg.contains('<!doctype') ||
              msg.contains('<html'))
          ? 'Invalid server response. This may not be an Odoo server. '
                'Check if HTTPS should be HTTP.'
          : 'Server returned an unexpected data format. '
                'Please verify this is a valid Odoo server URL.';
      _resetDatabaseState();
    } on HttpException catch (e) {
      final msg = e.message.toLowerCase();
      errorMessage =
          (msg.contains('301') ||
              msg.contains('302') ||
              msg.contains('redirect'))
          ? 'Server redirected the request. Try switching between HTTP and HTTPS.'
          : 'HTTP error. Please verify the server URL is correct.';
      _resetDatabaseState();
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('ssl') ||
          msg.contains('certificate') ||
          msg.contains('tls') ||
          msg.contains('handshake')) {
        errorMessage =
            'SSL/Certificate error. Try switching from HTTPS to HTTP '
            'or contact your administrator.';
      } else if (msg.contains('http') && msg.contains('https')) {
        errorMessage =
            'Protocol mismatch. Try switching between HTTP and HTTPS.';
      } else if (msg.contains('refused') || msg.contains('unreachable')) {
        errorMessage =
            'Cannot reach the server. Please check the URL and your internet connection.';
      } else {
        errorMessage =
            'Unable to connect to server. Please verify the server URL is correct.';
      }
      _resetDatabaseState();
    } finally {
      isLoadingDatabases = false;
      _safeNotifyListeners();
    }
  }

  void _resetDatabaseState() {
    database = null;
    urlCheck = false;
    serverPicksDatabase = false;
    usesRememberedDatabase = false;
    dropdownItems.clear();
  }

  /// Adds the current server to the URL history, as a visible list does.
  Future<void> _rememberServerUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fullUrl = getFullUrl();
      if (fullUrl.isEmpty) return;
      List<String> urls = prefs.getStringList('previous_server_urls') ?? [];
      if (!urls.contains(fullUrl)) {
        urls.insert(0, fullUrl);
        if (urls.length > 10) urls = urls.take(10).toList();
        await prefs.setStringList('previous_server_urls', urls);
        _previousUrls = urls;
      }
    } catch (_) {}
  }

  /// Reads the database a server picks for itself by signing in through
  /// Odoo's login form, and stores it in [database]. Used when no database
  /// name is known yet. Returns false, with [errorMessage] set, on failure.
  ///
  /// With two-factor authentication the name is read from the half-signed-in
  /// session, so the normal sign-in that follows reports the 2FA requirement.
  Future<bool> resolveServerDatabase({
    required String serverUrl,
    required String userLogin,
    required String password,
  }) async {
    try {
      database = await OdooServerDatabase.resolveDatabase(
        serverUrl: serverUrl,
        login: userLogin,
        password: password,
      );
      return true;
    } on ServerDatabaseTwoFactorRequired catch (e) {
      final name = await OdooServerDatabase.databaseOfSession(
        serverUrl: serverUrl,
        sessionId: e.sessionId,
      );
      if (name == null) {
        errorMessage =
            'Could not complete sign-in on this server. '
            'Please try again.';
        return false;
      }
      database = name;
      return true;
    } on ServerDatabaseSignInException catch (e) {
      errorMessage = e.message;
      return false;
    }
  }

  String _formatOdooError(OdooException e) {
    final message = e.message.toLowerCase();
    if (message.contains('404') || message.contains('not found')) {
      return 'Server not found. Please verify your server URL is correct and the server is running.';
    } else if (message.contains('403') || message.contains('forbidden')) {
      return 'Access denied. The server may not allow database listing or requires authentication.';
    } else if (message.contains('500') ||
        message.contains('internal server error')) {
      return 'Server error occurred. Please contact your system administrator or try again later.';
    } else if (message.contains('timeout') || message.contains('timed out')) {
      return 'Connection timed out. Please check your internet connection and try again.';
    } else if (message.contains('ssl') || message.contains('certificate')) {
      return 'SSL certificate error. Try using HTTP instead of HTTPS, or contact your administrator.';
    } else if (message.contains('connection refused') ||
        message.contains('refused')) {
      return 'Connection refused. Please verify the server URL and port number are correct.';
    } else {
      return 'Unable to connect to server. Please check your server URL and internet connection.';
    }
  }

  void setDatabase(String? value) {
    database = value;
    notifyListeners();
  }

  Future<LoginResult> login(BuildContext context) async {
    if (!(formKey.currentState?.validate() ?? false)) {
      return LoginResult.invalidCredentials;
    }
    isLoading = true;
    errorMessage = null;
    accessDenial = null;
    disableFields = true;
    _safeNotifyListeners();

    try {
      final serverUrl = _normalizeUrl(urlController.text);
      final userLogin = emailController.text.trim();
      final password = passwordController.text.trim();

      if (serverUrl.isEmpty || userLogin.isEmpty || password.isEmpty) {
        throw Exception('Please fill in all required fields.');
      }

      if (database == null || database!.isEmpty) {
        final resolved = await resolveServerDatabase(
          serverUrl: serverUrl,
          userLogin: userLogin,
          password: password,
        );
        if (!resolved) return LoginResult.invalidCredentials;
      }

      final loginSuccess = await OdooSessionManager.loginAndSaveSession(
        serverUrl: serverUrl,
        database: database!,
        userLogin: userLogin,
        password: password,
      );

      if (loginSuccess == LoginStatus.success) {
        // Gate the freshly authenticated session before it is allowed to
        // become "the" session: a server without the Expenses module, or a
        // portal user, must be signed straight back out rather than landing on
        // screens that can only fail.
        final accessService = ExpenseAccessService();

        if (!await accessService.isExpenseModuleInstalled()) {
          await OdooSessionManager.logout();
          return LoginResult.moduleMissing;
        }

        final denial = await accessService.checkUserAccess();
        if (denial != null) {
          accessDenial = denial;
          errorMessage = denial.message;
          await OdooSessionManager.logout();
          return LoginResult.accessDenied;
        }

        await _saveCredentials();
        await _setAuthenticationTimestamp();
        await OdooServerDatabase.rememberDatabase(serverUrl, database!);

        /// Store account in SessionService for account switching
        try {
          final sessionService = SessionService.instance;
          final currentSession = await OdooSessionManager.getCurrentSession();

          if (currentSession != null) {
            // await sessionService.storeAccount(currentSession, password);
          }
        } catch (e) {}

        return LoginResult.success;
      } else {
        if (loginSuccess == LoginStatus.twoFactorEnabled) {
          return LoginResult.twoFactorRequired;
        }

        errorMessage = 'Login failed. Please check your credentials.';
        return LoginResult.invalidCredentials;
      }
    } on DatabaseExpiredException {
      errorMessage = DatabaseExpiredException.message;
      return LoginResult.databaseExpired;
    } on OdooException catch (e) {
      // Odoo answers with its own error map; only fall back to the shared
      // classifier when it carries nothing recognisable.
      final failure = classifyAuthFailure(e);
      errorMessage = failure == AuthFailure.unknown
          ? _formatOdooError(e)
          : authFailureMessage(e);
      return failure == AuthFailure.network
          ? LoginResult.networkError
          : LoginResult.invalidCredentials;
    } catch (e) {
      errorMessage = authFailureMessage(e);
      return classifyAuthFailure(e) == AuthFailure.network
          ? LoginResult.networkError
          : LoginResult.invalidCredentials;
    } finally {
      isLoading = false;
      disableFields = false;
      _safeNotifyListeners();
    }
  }

  Future<void> _setAuthenticationTimestamp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentTime = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt('lastSuccessfulAuth', currentTime);
    } catch (_) {}
  }

  bool isValidUrl(String url) {
    try {
      String urlToValidate = url.trim();
      if (!urlToValidate.startsWith('http://') &&
          !urlToValidate.startsWith('https://')) {
        urlToValidate = '$_selectedProtocol$urlToValidate';
      }
      final uri = Uri.parse(urlToValidate);
      return uri.hasScheme && uri.host.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  bool get isFormReady {
    return urlController.text.trim().isNotEmpty &&
        emailController.text.trim().isNotEmpty &&
        passwordController.text.trim().isNotEmpty &&
        (databaseSettled || (database != null && database!.isNotEmpty)) &&
        !isLoading &&
        !isLoadingDatabases;
  }

  Future<void> onLoginSuccessFromSession(
    Map<String, dynamic> sessionInfo, {
    required String login,
    required String password2,
    required String serverUrls,
    required String databses,
    required String sessionId,
    bool usesTwoFactor = false,
    bool persistToPrefs = true,
  }) async {
    try {
      final Map<String, dynamic> userCompanies =
          sessionInfo['user_companies'] as Map<String, dynamic>;

      final List<Company> allowedCompanies =
          (userCompanies['allowed_companies'] as Map<String, dynamic>).values
              .map<Company>(
                (e) => Company(id: e['id'] as int, name: e['name'] as String),
              )
              .toList();

      final odooSession = OdooSession(
        id: sessionId,
        userId: sessionInfo['uid'],
        partnerId: sessionInfo['partner_id'],
        userLogin: sessionInfo['username'],
        dbName: sessionInfo['db'],
        companyId: sessionInfo['user_companies']['current_company'],
        userLang: sessionInfo['user_context']['lang'],
        userTz: sessionInfo['user_context']['tz'],
        isSystem: sessionInfo['is_system'] ?? false,
        allowedCompanies: allowedCompanies,
        userName: sessionInfo['username'],
        // Reduced to the bare major, which is what a password login stores
        // (odoo_rpc reads `server_version_info[0]`). Taking `server_version`
        // verbatim here made a 2FA sign-in save "19.0" where the same server
        // signed in without 2FA saved "19", and every `== '19'` check in the
        // app then disagreed depending on how the user had logged in.
        serverVersion: OdooVersion.normalize(
          sessionInfo['server_version'] ?? sessionInfo['server_version_info'],
        ),
      );

      /// Persist last used server + database (optional)
      if (persistToPrefs) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('lastServerUrl', sessionInfo['server_url'] ?? '');
        await prefs.setString('lastDatabase', sessionInfo['db'] ?? '');

        /// Mark logged in
        await prefs.setBool('isLoggedIn', true);
      }

      final clientnew = buildOdooClient(serverUrls, sessionId: odooSession);

      client = clientnew;

      final userAlowedCompany =
          await OdooSessionManager.getAllowedCompaniesList();

      await OdooSessionManager.saveSessionFromExistingSession(
        client!,
        client!.sessionId!,
        serverUrls,
        password2,
        usesTwoFactor: usesTwoFactor,
        persist: persistToPrefs,
      );

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }
}
