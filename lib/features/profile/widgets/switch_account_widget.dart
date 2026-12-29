import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import '../../../../provider/common_provider.dart';
import '../../../../provider/expense_provider.dart';
import '../../home/loading.dart';
import '../../../core/models/appsession.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/biometric_context_service.dart';
import '../../../core/services/expense_access_service.dart';
import '../../../core/utils/database_expiry.dart';
import '../../../shared/widgets/dialogs/access_denied_dialog.dart';
import '../../../shared/widgets/dialogs/common_dialog.dart';
import '../../../shared/widgets/dialogs/module_missing_dialog.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../login/utils/auth_failure.dart';
import '../../login/pages/credentials_screen.dart';
import '../../../core/routing/page_transition.dart';
import '../../login/pages/otp_page.dart';
import '../../login/pages/server_setup_screen.dart';
import '../providers/profile_provider.dart';

class SwitchAccountWidget extends StatefulWidget {
  const SwitchAccountWidget({super.key});

  @override
  State<SwitchAccountWidget> createState() => _SwitchAccountWidgetState();
}

class _SwitchAccountWidgetState extends State<SwitchAccountWidget> {
  /// Identity of the account currently being switched to, or null when idle.
  /// Shown as dots in that tile's trailing slot; blocks further taps.
  String? _switchingKey;

  String _accountKey(Map<String, dynamic> account) =>
      '${account['serverUrl']}|${account['database']}|${account['userId']}|'
      '${account['username'] ?? account['userName']}';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color subtitleColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final Color iconColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;

    return Consumer<SessionService>(
      builder: (context, sessionService, child) {
        final currentSession = sessionService.currentSession;

        final otherAccounts = currentSession == null
            ? const <Map<String, dynamic>>[]
            : sessionService.storedAccounts
                  .where((account) => !sessionService.isCurrentAccount(account))
                  .toList();

        final accountCount = otherAccounts.length;

        return ExpansionTile(
          // No ExpansionTile border: it draws its own dark line above and
          // below when open, on top of the Dividers the card already has.
          shape: const Border(),
          collapsedShape: const Border(),
          leading: HugeIcon(
            icon: HugeIcons.strokeRoundedUserSwitch,
            color: iconColor,
          ),
          title: const Text(
            'Switch Accounts',
            style: TextStyle(fontWeight: FontWeight.w500),
          ),
          subtitle: Text(
            accountCount > 0
                ? '$accountCount other account${accountCount != 1 ? 's' : ''} available'
                : 'Add multiple accounts to switch quickly',
            style: TextStyle(color: subtitleColor),
          ),
          children: [
            if (accountCount == 0)
              _buildEmptyState(context, sessionService)
            else
              ...otherAccounts.map(
                (account) => _buildAccountTile(
                  context,
                  account,
                  sessionService,
                  isCurrent: false,

                  /// Always false since we filtered out current
                ),
              ),
            _buildAddAccountButton(context),
          ],
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, SessionService sessionService) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedUserAdd01,
              size: 30,
              color: Theme.of(context).primaryColor,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No Other Accounts',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add multiple accounts to switch between them quickly',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountTile(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService, {
    required bool isCurrent,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isBusy = _switchingKey != null;
    final isSwitchingThis = _switchingKey == _accountKey(account);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: isCurrent
            ? (isDark ? Colors.blue[900]!.withOpacity(0.3) : Colors.blue[50])
            : (isDark ? Colors.grey[800] : Colors.grey[50]),
        border: Border.all(
          color: isCurrent
              ? (isDark ? Colors.blue[700]! : Colors.blue[300]!)
              : (isDark ? Colors.grey[700]! : Colors.grey[200]!),
          width: isCurrent ? 2 : 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: _buildUserAvatar(account, isCurrent, isDark),
        title: Row(
          children: [
            Expanded(
              child: Text(
                account['userName'] ?? 'Unknown User',
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 14,
                  fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (isCurrent)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? Colors.blue[700] : Colors.blue[600],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, size: 14, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      'Current',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              account['database'] ?? 'Unknown Database',
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
                fontSize: 12,
              ),
            ),
            if (!isCurrent &&
                (account['needsReauth']?.toString() == 'true' ||
                    account['password']?.toString().isEmpty == true))
              Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 12,
                    color: Colors.orange[600],
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Needs re-authentication',
                    style: TextStyle(
                      color: Colors.orange[600],
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
          ],
        ),
        // Tapping the tile switches; the overflow menu is where an account is
        // removed, so the two actions can't be hit by mistake for each other.
        trailing: isCurrent
            ? null
            : isSwitchingThis
            ? Padding(
                padding: const EdgeInsets.all(12),
                child: LoadingAnimationWidget.staggeredDotsWave(
                  color: Theme.of(context).primaryColor,
                  size: 22,
                ),
              )
            : PopupMenuButton<String>(
                enabled: !isBusy,
                icon: Icon(
                  Icons.more_vert,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  size: 18,
                ),
                color: isDark ? Colors.grey[900] : Colors.white,
                elevation: 8,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                onSelected: (value) async {
                  if (value == 'remove') {
                    await _removeAccount(context, account, sessionService);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: Colors.red[600],
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Remove',
                          style: TextStyle(
                            color: Colors.red[600],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        onTap: isCurrent || isBusy
            ? null
            : () async {
                await _switchAccount(context, account, sessionService);
              },
      ),
    );
  }

  Widget _buildAddAccountButton(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () {
          // Prefilled from the account in use: adding a second account on the
          // same server is the common case, and retyping the URL and database
          // for it is pure friction.
          final current = Provider.of<SessionService>(
            context,
            listen: false,
          ).currentSession;

          Navigator.push(
            context,
            dynamicRoute(
              context,
              ServerSetupScreen(
                isAddingAccount: true,
                initialUrl: current?.serverUrl,
                initialDatabase: current?.database,
              ),
            ),
          );
        },
        icon: const HugeIcon(icon: HugeIcons.strokeRoundedUserAdd01, size: 18),
        label: const Text('Add Account'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).primaryColor,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  Future<void> _switchAccount(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    /// Check if account needs re-authentication
    final needsReauth = account['needsReauth']?.toString() == 'true';
    final hasEmptyPassword = account['password']?.toString().isEmpty == true;

    if (needsReauth || hasEmptyPassword) {
      Navigator.push(
        context,
        dynamicRoute(
          context,
          CredentialsScreen(
            url: account['serverUrl'] ?? '',
            database: account['database'] ?? '',
            prefilledUsername: account['username'] ?? account['userName'],
          ),
        ),
      );
      return;
    }

    // The loading state lives in the tapped tile; every path out of the switch
    // below clears it, and `finally` guarantees it.
    if (_switchingKey != null) return;
    final switchKey = _accountKey(account);
    setState(() => _switchingKey = switchKey);
    void dismissLoading() {
      if (mounted && _switchingKey == switchKey) {
        setState(() => _switchingKey = null);
      }
    }

    try {
      await _performDirectAccountSwitch(
        context,
        account,
        sessionService,
        dismissLoading,
      );
    } catch (e) {
      if (context.mounted) {
        dismissLoading();

        // No dialog and no navigation: the account was fine, so the user stays
        // exactly where they were, on the account they were already using.
        if (e is DatabaseExpiredException) {
          CustomSnackbar.showError(context, DatabaseExpiredException.message);
          return;
        }

        /// Handle re-authentication case
        if (e.toString().toLowerCase().contains('authentication') ||
            e.toString().toLowerCase().contains('password') ||
            e.toString().toLowerCase().contains('credentials')) {
          Navigator.push(
            context,
            dynamicRoute(
              context,
              CredentialsScreen(
                url: account['serverUrl'] ?? '',
                database: account['database'] ?? '',
                prefilledUsername: account['username'] ?? account['userName'],
              ),
            ),
          );
        } else {
          _showErrorDialog(
            context,
            'Switch Failed',
            _parseAccountSwitchError(e.toString()),
          );
        }
      }
    } finally {
      dismissLoading();
    }
  }

  Future<void> _removeAccount(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    final label = _accountLabel(account);

    // Routed through the shared confirm dialog so this looks like every other
    // confirmation in the app, rather than a hand-rolled pair of buttons. The
    // database is named because the same person is often saved on several.
    final confirmed = await CommonDialog.confirm(
      context,
      title: 'Remove Account',
      message:
          'Remove $label${_databaseSuffix(account)} from your saved accounts? '
          'You will need to sign in again to add it back.',
      confirmText: 'Remove',
      cancelText: 'Cancel',
    );

    if (confirmed != true) return;

    // Removed by identity, not by position: the list may have shifted while
    // the dialog was open, and a user id alone is shared by every database.
    final removed = await sessionService.removeAccount(account);

    if (!context.mounted) return;
    CustomSnackbar.show(
      context: context,
      title: removed ? 'Success' : 'Error',
      message: removed
          ? '$label removed'
          : 'Could not remove $label. Please try again.',
      type: removed ? SnackbarType.success : SnackbarType.error,
    );
  }

  String _accountLabel(Map<String, dynamic> account) {
    for (final key in ['userName', 'username', 'email']) {
      final value = account[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'this account';
  }

  String _databaseSuffix(Map<String, dynamic> account) {
    final database = account['database']?.toString().trim() ?? '';
    return database.isEmpty ? '' : ' ($database)';
  }

  Widget _buildUserAvatar(
    Map<String, dynamic> account,
    bool isCurrent,
    bool isDark,
  ) {
    final serverUrl = account['serverUrl'] as String?;
    final userId = account['userId'];

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark ? Colors.grey[600]! : Colors.grey[300]!,
          width: 2,
        ),
      ),
      child: ClipOval(
        child: _buildAvatarImage(serverUrl, userId, isCurrent, isDark, account),
      ),
    );
  }

  Widget _buildAvatarImage(
    String? serverUrl,
    dynamic userId,
    bool isCurrent,
    bool isDark, [
    Map<String, dynamic>? account,
  ]) {
    /// Prefer stored base64 image if available
    final imageBase64 = account != null
        ? account['imageBase64'] as String?
        : null;
    if (imageBase64 != null && imageBase64.isNotEmpty) {
      try {
        return Image.memory(
          const Base64Decoder().convert(imageBase64),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return CircleAvatar(
              radius: 34,
              backgroundColor: isDark ? Colors.grey[700] : Colors.grey[300],
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedUserCircle,
                size: 30,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
            );
          },
        );
      } catch (e) {}
    }

    if (serverUrl == null || userId == null) {
      return _buildDefaultAvatar(isCurrent, isDark, account);
    }

    /// Try avatar URL
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final avatarUrl =
        '$serverUrl/web/image?model=res.users&id=$userId&field=image_128&unique=$timestamp';

    return CachedNetworkImage(
      imageUrl: avatarUrl,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (context, url) {
        return Container(
          alignment: Alignment.center,
          color: isDark ? Colors.grey[700] : Colors.grey[100],
          child: HugeIcon(
            icon: HugeIcons.strokeRoundedUser,
            size: 20,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
        );
      },
      errorWidget: (context, url, error) {
        return _buildDefaultAvatar(isCurrent, isDark, account);
      },
    );
  }

  Widget _buildDefaultAvatar(
    bool isCurrent,
    bool isDark, [
    Map<String, dynamic>? account,
  ]) {
    final userName = account?['userName'] as String?;
    if (userName != null && userName.isNotEmpty) {
      final initials = _getUserInitials(userName);
      return Container(
        color: isDark ? Colors.grey[700] : Colors.grey[100],
        child: Center(
          child: Text(
            initials,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey[300] : Colors.grey[700],
            ),
          ),
        ),
      );
    }

    return Container(
      alignment: Alignment.center,
      color: isDark ? Colors.grey[700] : Colors.grey[100],
      child: HugeIcon(
        icon: HugeIcons.strokeRoundedUser,
        size: 20,
        color: isDark ? Colors.grey[400] : Colors.grey[600],
      ),
    );
  }

  String _getUserInitials(String userName) {
    final parts = userName.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    } else if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0].substring(0, 1).toUpperCase();
    }
    return 'U';
  }

  /// [dismissLoading] takes down the caller's "Switching Account…" dialog.
  /// It is called on every way out — success, refusal, second factor and
  /// failure — because the dialog is modal and barrier-dismissible is off, so
  /// anything this method forgets leaves the user stuck on a spinner.
  Future<void> _performDirectAccountSwitch(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
    VoidCallback dismissLoading,
  ) async {
    final biometricContext = BiometricContextService();
    biometricContext.startAccountOperation('account_switch');

    /// Rollback target: the account the user is switching away from.
    final previousSession = sessionService.currentSession;

    try {
      final username =
          account['username']?.toString() ?? account['userName']?.toString();

      final password =
          await sessionService.retrievePasswordWithMultiplePatterns(account) ??
          '';

      // Reinstating the saved session cookie is tried first: it costs one
      // cheap probe instead of a full login, and it is the only way an account
      // protected by a second factor can be switched to without sending the
      // user back through the TOTP screen every time.
      AppSessionData? newSession;
      final restored = sessionService.buildSessionFromStoredAccount(
        account,
        password,
      );

      if (restored != null) {
        await sessionService.updateSessionDirectly(restored);
        if (await sessionService.isRestoredSessionLive(restored.userId)) {
          // A live saved session never goes through `authenticate`, which is
          // where a fresh sign-in is checked, so its database's expiry has to
          // be read here — on the client of the session just reinstated. The
          // check comes before anything else is allowed to treat it as the
          // new account.
          final client = await OdooSessionManager.getClientEnsured();
          if (await DatabaseExpiry.isExpired(client)) {
            await _restoreSession(previousSession, sessionService);
            throw const DatabaseExpiredException();
          }
          newSession = restored;
        } else {
          // The cookie is dead, so put the previous account back before the
          // password login below replaces the active session.
          await _restoreSession(previousSession, sessionService);
        }
      }

      // Only the password login needs a password. The message is one that
      // [_parseAccountSwitchError] reads as "sign in to this account again".
      if (newSession == null && password.isEmpty) {
        throw Exception('Authentication failed: no saved password');
      }

      newSession ??= await OdooSessionManager.authenticate(
        serverUrl: account['serverUrl'],
        database: account['database'],
        username: username ?? '',
        password: password,
      );

      if (newSession == null) throw Exception('Authentication failed');

      // The new session is already active inside OdooSessionManager, so a
      // refusal has to restore the account the user was on before showing why.
      final accessService = ExpenseAccessService();

      if (!await accessService.isExpenseModuleInstalled()) {
        await _restoreSession(previousSession, sessionService);
        biometricContext.endAccountOperation('account_switch');
        if (!context.mounted) return;
        dismissLoading();
        await showModuleMissingDialog(context, actionLabel: 'OK');
        return;
      }

      final denial = await accessService.checkUserAccess();
      if (denial != null) {
        await _restoreSession(previousSession, sessionService);
        biometricContext.endAccountOperation('account_switch');
        if (!context.mounted) return;
        dismissLoading();
        await showAccessDeniedDialog(context, denial: denial);
        return;
      }

      final selectedCompany = newSession.companyId;

      final fixedSession = newSession.copyWith(
        selectedCompanyId: selectedCompany,
        allowedCompanyIds: newSession.allowedCompanyIds,
      );

      /// Save corrected session
      await fixedSession.saveToPrefs();
      await OdooSessionManager.updateSession(fixedSession);
      sessionService.updateSession(fixedSession);

      if (!context.mounted) return;

      // Emptied only once the new session is the saved one, so nothing can
      // refetch against a half-switched account. These providers are
      // registered in main.dart and outlive the switch, so whatever they hold
      // belongs to the account being left.
      Provider.of<CommonProvider>(context, listen: false).reset();
      Provider.of<ExpenseProvider>(context, listen: false).reset();
      // ProfileProvider caches field names it resolved against the previous
      // server. Odoo fails the *entire* read for one unrecognized field, so a
      // stale `mobile` carried onto a 19 database costs phone, street, city
      // and zip as well. The refetch is left to Loading below, which awaits
      // it before it shows the dashboard.
      context.read<ProfileProvider>().resetState();

      dismissLoading();

      // Straight to the startup loader, not back through AppEntry. AppEntry
      // resolves cold-start state — session validity, a session-info probe,
      // the module check, the access check — all of which this method just
      // did against this very account. Repeating them costs a second round of
      // RPCs, and it can land somewhere other than the dashboard: the lock
      // screen once the biometric grace period has run out mid-probe, or the
      // server setup screen if one of them merely times out. Loading refetches
      // the role, the companies and the profile and then replaces the whole
      // stack with the home screen, which is what a switch should look like.
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const Loading()),
        (_) => false,
      );

      biometricContext.endAccountOperation('account_switch');
    } catch (e) {
      biometricContext.endAccountOperation('account_switch');
      // Before anything else: this catch either routes to the TOTP screen or
      // rethrows, and both used to happen with the spinner still up.
      dismissLoading();

      if (!isTwoFactorError(e)) {
        // Anything else is the caller's to report. Swallowing it here left the
        // sheet exactly as it was — spinner gone, account unchanged, nothing
        // said — which is indistinguishable from the tap never registering.
        rethrow;
      }

      final baseurl = account['serverUrl'];
      final protocol = baseurl.startsWith("https://") ? "https://" : "https://";

      final password = await sessionService
          .retrievePasswordWithMultiplePatterns(account);

      if (password == null || password.isEmpty) {
        throw Exception('No password found for account');
      }
      if (!context.mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TotpPage(
            protocol: protocol,
            serverUrl: baseurl,
            database: account['database'],
            username: account['username'],
            password: password,
            addaccount: true,
          ),
        ),
      );
    }
  }

  /// Puts [previous] back as the active session after a refused switch, so the
  /// user stays signed in to the account they were already using.
  Future<void> _restoreSession(
    AppSessionData? previous,
    SessionService sessionService,
  ) async {
    if (previous == null) return;
    try {
      await previous.saveToPrefs();
      await OdooSessionManager.updateSession(previous);
      sessionService.updateSession(previous);
    } catch (_) {
      /// Best effort: the dialog still tells the user what happened.
    }
  }

  String _parseAccountSwitchError(String error) {
    final errorLower = error.toLowerCase();

    // First, because the message says "database" and would otherwise be
    // caught by the wrong-database case below.
    if (errorLower.contains(DatabaseExpiredException.message.toLowerCase())) {
      return DatabaseExpiredException.message;
    }

    if (errorLower.contains('access denied') ||
        errorLower.contains('invalid login') ||
        errorLower.contains('authentication failed') ||
        errorLower.contains('wrong login/password') ||
        errorLower.contains('invalid username or password') ||
        errorLower.contains('login failed')) {
      return 'Authentication failed. This account may need re-authentication.';
    }

    if (errorLower.contains('database') && errorLower.contains('not found')) {
      return 'Database not found. Please check your server configuration.';
    }

    if (errorLower.contains('connection') ||
        errorLower.contains('network') ||
        errorLower.contains('timeout') ||
        errorLower.contains('unreachable')) {
      return 'Unable to connect to server. Please check your internet connection.';
    }

    if (errorLower.contains('500') ||
        errorLower.contains('internal server error')) {
      return 'Server error occurred. Please try again later.';
    }

    if (errorLower.contains('permission') || errorLower.contains('access')) {
      return 'Access denied. Please check your user permissions.';
    }

    return 'Failed to switch account. Please try again or re-add this account.';
  }

  void _showErrorDialog(BuildContext context, String title, String message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 24,
                color: Colors.red.shade400,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 15, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
