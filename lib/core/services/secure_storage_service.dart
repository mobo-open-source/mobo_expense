import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Service for securely storing sensitive data like passwords
/// Uses platform-specific secure storage (Keychain on iOS, Keystore on Android)
class SecureStorageService {
  static final SecureStorageService instance = SecureStorageService._internal();
  SecureStorageService._internal();

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  /// Key for the signed-in account's Odoo session id.
  static const String currentSessionIdKey = 'current_session_id';

  /// Key for a saved account's session id, derived from the account's identity
  /// (user, server and database) so two accounts never share one.
  static String accountSessionIdKey({
    required Object? userId,
    required Object? serverUrl,
    required Object? database,
  }) {
    final server = (serverUrl?.toString() ?? '')
        .trim()
        .replaceAll(RegExp(r'/+$'), '')
        .toLowerCase();
    return 'account_session_id|$userId|$server|$database';
  }

  /// An Odoo session id is a bearer credential: whoever holds it is signed in
  /// as that user. It lives here, in the Keystore / Keychain, never in
  /// SharedPreferences, which is a plain readable file.
  Future<void> writeSessionId(String key, String? sessionId) async {
    if (sessionId == null || sessionId.isEmpty) {
      await _storage.delete(key: key);
      return;
    }
    await _storage.write(key: key, value: sessionId);
  }

  Future<String?> readSessionId(String key) async {
    try {
      final value = await _storage.read(key: key);
      return (value == null || value.isEmpty) ? null : value;
    } catch (_) {
      // A key the platform can no longer decrypt reads as "no session", which
      // sends the user to sign in again rather than crashing at launch.
      return null;
    }
  }

  Future<void> deleteSessionId(String key) => _storage.delete(key: key);

  /// Store a password securely
  Future<void> storePassword(String key, String password) async {
    if (password.isEmpty) return;
    await _storage.write(key: key, value: password);
  }

  /// Retrieve a password securely
  Future<String?> getPassword(String key) async {
    return await _storage.read(key: key);
  }

  /// Delete a specific password
  Future<void> deletePassword(String key) async {
    await _storage.delete(key: key);
  }

  /// Delete multiple passwords by pattern
  Future<void> deletePasswordsByPattern(String pattern) async {
    final allKeys = await _storage.readAll();
    for (final key in allKeys.keys) {
      if (key.contains(pattern)) {
        await _storage.delete(key: key);
      }
    }
  }

  /// Clear all stored passwords
  Future<void> clearAll() async {
    await _storage.deleteAll();
  }

  /// Check if a password exists for a key
  Future<bool> hasPassword(String key) async {
    final value = await _storage.read(key: key);
    return value != null && value.isNotEmpty;
  }
}
