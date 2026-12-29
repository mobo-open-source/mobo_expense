import '../models/appsession.dart';
import 'odoo_session_manager.dart';

/// Why [ExpenseAccessService.checkUserAccess] refused the currently
/// authenticated user.
enum AccessDenial {
  /// The user is a portal or public user (`res.users.share == true`) — never
  /// an internal employee, regardless of any group it happens to carry.
  portalUser,

  /// An internal user, but one the server will not let read or write
  /// `hr.expense` — the model every screen in this app is built on.
  noExpenseAccess,

  /// An internal user whose Expenses privilege is "No": they hold none of
  /// Odoo's `hr_expense` groups.
  ///
  /// Odoo itself still lets such a user file their own expenses — the
  /// `hr.expense` ACL is granted to `base.group_user`, not to the privilege —
  /// so this refusal is this app's own rule, not the server's: the app is for
  /// people who have been given an Expenses role.
  noExpenseRole,
}

extension AccessDenialMessage on AccessDenial {
  String get message => switch (this) {
    AccessDenial.portalUser =>
      'Portal users cannot use this app. Please log in with an internal '
          'user account.',
    AccessDenial.noExpenseAccess =>
      'This user account does not have Expenses access. Please contact your '
          'administrator.',
    AccessDenial.noExpenseRole =>
      'This user account has no Expenses access. Please ask your '
          'administrator to set the Expenses role on your user '
          '(Team Approver, All Approver or Administrator).',
  };
}

/// The app's two roles, resolved from the Odoo groups the user actually
/// carries.
///
/// The backend's Expenses privilege has four levels — Employee (implied by
/// `base.group_user`), Team Approver, All Approver and Administrator — and
/// this app collapses them onto two: only `hr_expense.group_hr_expense_manager`
/// ("Administrator" in Odoo's own UI) is an admin here, everyone else is a
/// user. Because each of those groups implies the one below it, testing the
/// Administrator group alone is enough to tell the two apart.
enum ExpenseRole {
  /// Sees and manages their own expenses only.
  user,

  /// Odoo's Expenses *Administrator*: company-wide expenses, approvals and
  /// reporting.
  administrator,
}

/// Thrown when the account being switched to cannot use this app, so the
/// caller can tell the user why instead of reporting a generic failure.
class AccountAccessDeniedException implements Exception {
  const AccountAccessDeniedException(this.denial);

  final AccessDenial denial;

  String get message => denial.message;

  @override
  String toString() => message;
}

/// Checks whether the currently authenticated session is allowed to use this
/// app: the `hr_expense` module must be installed, and the user must be an
/// internal user who can work with `hr.expense`.
///
/// Both checks read the *current* session fresh on every call rather than
/// caching: an account switch must never see an answer computed for the
/// previous account.
class ExpenseAccessService {
  static const List<String> requiredModules = ['hr_expense'];

  /// Odoo's Expenses groups, in the backend's own order of increasing rights.
  static const String employeeGroup = 'base.group_user';
  static const String teamApproverGroup =
      'hr_expense.group_hr_expense_team_approver';
  static const String allApproverGroup = 'hr_expense.group_hr_expense_user';
  static const String administratorGroup =
      'hr_expense.group_hr_expense_manager';

  static String? _pendingSignOutMessage;

  /// Records [message] to be shown once the app lands back on the login flow
  /// after [AppEntry] signs a user out because their already-active session
  /// failed the module/access check on resume.
  static void setPendingSignOutMessage(String message) {
    _pendingSignOutMessage = message;
  }

  /// Returns the message set by [setPendingSignOutMessage], clearing it so it
  /// is only ever shown once.
  static String? consumePendingSignOutMessage() {
    final message = _pendingSignOutMessage;
    _pendingSignOutMessage = null;
    return message;
  }

  /// True if this app's backing module is installed on the connected server.
  ///
  /// A newly-added account may briefly carry a stale company scope from the
  /// previously active account. The company-scoped probe can therefore report
  /// a false negative even when the module is installed. Retry without the
  /// company context and fail open on RPC errors so a transient/stale-company
  /// problem never signs a valid user out.
  Future<bool> isExpenseModuleInstalled() async {
    final checks = [
      () => OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'ir.module.module',
        'method': 'search_count',
        'args': [
          [
            ['name', 'in', requiredModules],
            ['state', '=', 'installed'],
          ],
        ],
        'kwargs': const {},
      }),
      () => OdooSessionManager.callKwWithCompany({
        'model': 'ir.module.module',
        'method': 'search_count',
        'args': [
          [
            ['name', 'in', requiredModules],
            ['state', '=', 'installed'],
          ],
        ],
        'kwargs': const {},
      }),
    ];

    bool sawRpcFailure = false;

    for (final check in checks) {
      try {
        final result = await check();
        if ((result is int ? result : 0) > 0) {
          return true;
        }
      } catch (_) {
        sawRpcFailure = true;
      }
    }

    if (sawRpcFailure) {
      return true;
    }

    return false;
  }

  /// Returns the reason the current user is refused, or null when they may
  /// proceed.
  ///
  /// The checks run from the broadest to the narrowest — is this an internal
  /// user at all, does it hold an Expenses role, and will the server actually
  /// let it touch `hr.expense` — so the message names the first thing an
  /// administrator would have to fix.
  ///
  /// `res.users.share` is checked first: it is a plain field read (never
  /// subject to `has_group`'s own-user restriction) and is the definitive
  /// "this is not an internal employee" signal on every version.
  Future<AccessDenial?> checkUserAccess() async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final userId = session?.userId;
      if (userId == null) return null;

      bool? isInternal;

      final read = await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [userId],
          ['share'],
        ],
        'kwargs': const {},
      });
      if (read is List && read.isNotEmpty) {
        final row = read.first;
        if (row is Map && row['share'] is bool) {
          if (row['share'] == true) return AccessDenial.portalUser;
          // `share == false` *is* the internal-user answer, so the group check
          // below is only worth a round trip when the field could not be read.
          isInternal = true;
        }
      }

      isInternal ??= await _hasGroup(userId, employeeGroup, session);
      // Only a definite `false` denies: an unanswerable probe must not lock a
      // user out (see the fail-open note at the end of this method).
      if (isInternal == false) return AccessDenial.noExpenseAccess;

      // The user must have been given an Expenses role. Testing the Team
      // Approver group alone is enough on every supported version: All
      // Approver implies it, and Administrator implies All Approver, so
      // anyone holding any of the three answers true here. A user whose
      // Expenses privilege is "No" holds none of them.
      //
      // This is stricter than Odoo, which lets any internal user file their
      // own expenses, and it is deliberate — see [AccessDenial.noExpenseRole].
      final hasExpenseRole = await _hasGroup(
        userId,
        teamApproverGroup,
        session,
      );
      if (hasExpenseRole == false) return AccessDenial.noExpenseRole;

      // Even with a role, the server can still refuse `hr.expense` outright
      // through a customised ACL, so the model's own permission is asked for
      // directly rather than inferred from the groups above.
      final canUseExpenses = await _canAccessExpenses(session);
      if (canUseExpenses == false) return AccessDenial.noExpenseAccess;

      return null;
    } catch (_) {
      // Fail open: never lock a user out over a transient RPC failure. A
      // genuine denial is re-checked on every login/switch/resume, so it
      // cannot be permanently bypassed by one flaky request.
      return null;
    }
  }

  /// The role the current user gets in this app, resolved from the backend's
  /// Expenses groups.
  ///
  /// Never throws: a server that cannot answer leaves the user with the
  /// lesser role rather than blocking the app on a failed probe, and the
  /// answer is recomputed on the next sign-in or account switch.
  Future<ExpenseRole> resolveRole() async {
    final session = await OdooSessionManager.getCurrentSession();
    final userId = session?.userId;
    if (userId == null) return ExpenseRole.user;

    final isAdministrator = await _hasGroup(
      userId,
      administratorGroup,
      session,
    );
    return isAdministrator == true
        ? ExpenseRole.administrator
        : ExpenseRole.user;
  }

  /// Convenience wrapper over [resolveRole] for the app's binary admin flag.
  Future<bool> isAdministrator() async =>
      await resolveRole() == ExpenseRole.administrator;

  /// Whether [userId] belongs to [groupXmlId], or null when the server could
  /// not be asked.
  ///
  /// `res.users.has_group` changed shape: Odoo 18 turned it into a record
  /// method taking `([uid], group)`, while 17 and older declare it
  /// `@api.model` and take `(group)` alone. The session's major version picks
  /// the right one, and the other is still tried as a fallback so a server
  /// whose version could not be read — or a backport that moved the method —
  /// does not turn into a false denial.
  Future<bool?> _hasGroup(
    int userId,
    String groupXmlId,
    AppSessionData? session,
  ) async {
    Future<dynamic> asRecordMethod() => OdooSessionManager.callKwWithCompany({
      'model': 'res.users',
      'method': 'has_group',
      'args': [
        [userId],
        groupXmlId,
      ],
      'kwargs': const {},
    });

    Future<dynamic> asModelMethod() => OdooSessionManager.callKwWithCompany({
      'model': 'res.users',
      'method': 'has_group',
      'args': [groupXmlId],
      'kwargs': const {},
    });

    final major = session?.odooMajorVersion;
    final isRecordMethod = major == null || major >= 18;
    final attempts = isRecordMethod
        ? [asRecordMethod, asModelMethod]
        : [asModelMethod, asRecordMethod];

    for (final attempt in attempts) {
      try {
        final result = await attempt();
        if (result is bool) return result;
      } catch (_) {
        // Fall through to the other calling convention.
      }
    }
    return null;
  }

  /// Whether the current user may read `hr.expense`, or null when the server
  /// could not be asked.
  ///
  /// Asked through the ORM's own permission API rather than by reading an
  /// error message: `has_access` on Odoo 18+, `check_access_rights` on 17 and
  /// older. Only if neither is available does this fall back to probing with a
  /// search and classifying the failure.
  Future<bool?> _canAccessExpenses(AppSessionData? session) async {
    final major = session?.odooMajorVersion;

    if (major == null || major >= 18) {
      try {
        final result = await OdooSessionManager.callKwWithCompany({
          'model': 'hr.expense',
          'method': 'has_access',
          // An empty id list asks about the model in general, which is
          // exactly the question here — record rules are not what decides
          // whether this app can be used at all.
          'args': [const <int>[], 'read'],
          'kwargs': const {},
        });
        if (result is bool) return result;
      } catch (_) {
        // Not available (or renamed): fall through to the older API.
      }
    }

    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'check_access_rights',
        'args': const ['read'],
        'kwargs': const {'raise_exception': false},
      });
      if (result is bool) return result;
    } catch (_) {
      // Fall through to the probe below.
    }

    return _probeExpenseAccess();
  }

  /// Last-resort access check for a server that answers neither `has_access`
  /// nor `check_access_rights`: the cheapest possible read, where only an
  /// explicit access error counts as a denial, so a dropped request cannot
  /// turn into a lockout.
  Future<bool?> _probeExpenseAccess() async {
    try {
      await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_count',
        'args': [
          [
            ['id', '=', 0],
          ],
        ],
        'kwargs': const {},
      });
      return true;
    } catch (e) {
      final message = e.toString().toLowerCase();
      final isAccessError =
          message.contains('accesserror') ||
          message.contains('access error') ||
          message.contains('not allowed to access') ||
          message.contains('do not have access') ||
          message.contains("n'êtes pas autorisé");
      return isAccessError ? false : null;
    }
  }
}
