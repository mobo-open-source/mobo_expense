import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'secure_storage_service.dart';

/// Moves passwords saved under keys that did not name a server to the
/// server-scoped keys of [SecureStorageService].
///
/// An old key was shared by every server that had the same user id (or login)
/// and database, so its value may belong to any one of them. It is carried over
/// only when a single server can claim it. Anything else is deleted and the
/// user types that password again: a password must never reach a server it was
/// not typed for.
class PasswordKeyMigration {
  PasswordKeyMigration._();

  static const String _doneFlag = 'server_scoped_passwords';

  static Future<void>? _running;

  /// Safe to call before every password read or write: it does its work once.
  /// A failure leaves the old keys in place for the next call to retry.
  static Future<void> ensureMigrated() =>
      _running ??= _migrate().whenComplete(() => _running = null);

  static Future<void> _migrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storage = SecureStorageService.instance;

      await _movePlaintextPasswords(prefs);
      if (prefs.getBool(_doneFlag) == true) return;

      final all = await storage.readAllValues();
      final oldKeys = all.keys.where(_isOldKey).toList();

      if (oldKeys.isNotEmpty) {
        final identities = _identities(prefs);
        for (final identity in identities) {
          final values = <String>{};

          void claim(String oldKey, bool Function(_Identity) alsoReads) {
            final value = all[oldKey];
            if (value == null || value.isEmpty) return;
            final contested = identities.any(
              (other) => other.server != identity.server && alsoReads(other),
            );
            if (!contested) values.add(value);
          }

          claim(
            'password_${identity.userId}_${identity.database}',
            (o) =>
                o.userId == identity.userId && o.database == identity.database,
          );
          claim(
            'password_${identity.login}_${identity.database}',
            (o) => o.login == identity.login && o.database == identity.database,
          );
          // The signed-in account's own keys did not even name a database.
          if (identity.isCurrent) {
            claim(
              'session_password_${identity.userId}',
              (o) => o.userId == identity.userId,
            );
            claim(
              'session_password_username_${identity.login}',
              (o) => o.login == identity.login,
            );
          }

          // Keys that disagree mean one was overwritten by another account,
          // and there is no telling which.
          if (values.length != 1) continue;

          final newKeys = [
            ...SecureStorageService.accountPasswordKeys(
              userId: identity.userId,
              login: identity.login,
              serverUrl: identity.server,
              database: identity.database,
            ),
            if (identity.isCurrent)
              ...SecureStorageService.sessionPasswordKeys(
                userId: identity.userId,
                login: identity.login,
                serverUrl: identity.server,
                database: identity.database,
              ),
          ];
          for (final key in newKeys) {
            if (!await storage.hasPassword(key)) {
              await storage.storePassword(key, values.single);
            }
          }
        }

        for (final key in oldKeys) {
          await storage.deletePassword(key);
        }
      }

      await prefs.setBool(_doneFlag, true);
    } catch (_) {}
  }

  static bool _isOldKey(String key) =>
      key.startsWith('password_') || key.startsWith('session_password_');

  /// Every saved account, and the signed-in one.
  static List<_Identity> _identities(SharedPreferences prefs) {
    final identities = <_Identity>[];

    void add(
      Object? userId,
      Object? login,
      Object? server,
      Object? database, {
      bool isCurrent = false,
    }) {
      final url = SecureStorageService.normalizeServerUrl(server);
      if (url.isEmpty) return;
      identities.add(
        _Identity('$userId', '$login', url, '$database', isCurrent),
      );
    }

    if (prefs.getBool('isLoggedIn') == true) {
      add(
        prefs.getInt('userId'),
        prefs.getString('userLogin'),
        prefs.getString('serverUrl'),
        prefs.getString('database'),
        isCurrent: true,
      );
    }

    for (final raw in prefs.getStringList('stored_accounts') ?? <String>[]) {
      try {
        final a = jsonDecode(raw) as Map;
        add(
          a['id'] ?? a['userId'],
          a['username'] ?? a['email'],
          a['serverUrl'] ?? a['url'],
          a['database'],
        );
      } catch (_) {}
    }

    return identities;
  }

  /// Builds older than secure storage kept passwords in SharedPreferences.
  static Future<void> _movePlaintextPasswords(SharedPreferences prefs) async {
    if (prefs.getBool('passwords_migrated') == true) return;

    for (final key in prefs.getKeys().toList()) {
      if (!key.startsWith('password_')) continue;
      final password = prefs.getString(key);
      if (password != null && password.isNotEmpty) {
        await SecureStorageService.instance.storePassword(key, password);
        await prefs.remove(key);
      }
    }

    await prefs.setBool('passwords_migrated', true);
  }
}

class _Identity {
  const _Identity(
    this.userId,
    this.login,
    this.server,
    this.database,
    this.isCurrent,
  );

  final String userId;
  final String login;
  final String server;
  final String database;
  final bool isCurrent;
}
