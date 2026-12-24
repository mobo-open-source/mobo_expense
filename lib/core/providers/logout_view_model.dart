import 'package:flutter/material.dart';
import 'package:mobo_expenses/core/constants/app_theme.dart';

import 'package:provider/provider.dart';
import '../../../main.dart';
import '../../../provider/auth_provider.dart';
import '../../../provider/common_provider.dart';
import '../../../provider/expense_provider.dart';
import '../../app_entry.dart';
import '../../provider/bottom_nav_provider.dart';
import '../../shared/widgets/dialogs/common_dialog.dart';
import '../services/session_service.dart';
import '../services/sign_out_scope.dart';
import '../../features/settings/providers/settings_provider.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../shared/widgets/loaders/loading_widget.dart';
import '../routing/page_transition.dart';
import '../../features/profile/providers/profile_provider.dart';

class LogoutViewModel extends ChangeNotifier {
  Future<void> confirmLogout(BuildContext context) async {
    // Routed through CommonDialog rather than a second hand-rolled
    // AlertDialog. This one styled Cancel as a bare TextButton while the
    // settings screen's version used a bordered one, so the same "Confirm
    // Logout" looked different depending on where it was opened from.
    //
    // Not marked destructive: signing out is final but destroys nothing, and
    // the error colour is reserved for actions that do.
    final confirmed = await CommonDialog.confirm(
      context,
      title: 'Confirm Logout',
      message: 'Are you sure you want to log out? Your session will be ended.',
      confirmText: 'Log Out',
      cancelText: 'Cancel',

      // No leading icon: the dialog this replaced showed the title alone,
      // and the tinted icon box added nothing a two-word title doesn't
      // already say.
    );

    if (confirmed == true && context.mounted) {
      await _performLogout(context);
    }
  }

  Future<void> _performLogout(BuildContext context) async {
    // Opened before the dialog and the delay below, not only when the session
    // is cleared: screens behind the dialog start failing as soon as the
    // providers are reset, which is before the session goes.
    SignOutScope.begin();

    BuildContext? dialogContext;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final color = isDark
            ? Colors.white
            : Theme.of(context).colorScheme.primary;
        return PopScope(
          canPop: false,
          child: Dialog(
            backgroundColor: isDark ? Colors.grey[900] : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            elevation: 8,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withOpacity(0.08),
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Builder(
                      builder: (_) {
                        final reduceMotion = context
                            .read<SettingsProvider>()
                            .reduceMotion;
                        if (reduceMotion) {
                          return Icon(
                            Icons.hourglass_empty_rounded,
                            color: color,
                            size: 50,
                          );
                        }
                        return LoadingWidget(
                          size: 50,
                          color: color,
                          variant: LoadingVariant.staggeredDots,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Logging out...',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Please wait while we process your request.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.grey[300] : Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    // Everything read off `context` is resolved before the first await, so
    // none of it depends on this screen still being mounted afterwards.
    final navigator = Navigator.of(context);
    final bottomNav = context.read<BottomNavProvider>();
    final expenseProvider = context.read<ExpenseProvider>();
    final commonProvider = context.read<CommonProvider>();
    final sessionService = context.read<SessionService>();
    final profileProvider = context.read<ProfileProvider>();

    await Future.delayed(const Duration(milliseconds: 900));

    expenseProvider.reset();
    // The search panel lives on CommonProvider, so signing out has to clear
    // that too — otherwise the next account to sign in on this device opens
    // the list with the previous one's filters already applied.
    commonProvider.reset();
    // Drops the cached profile *and* every field name discovered against this
    // server. ProfileProvider is registered once in main.dart and outlives
    // the account, so a schema resolved for a 17 database would otherwise be
    // sent to the 19 one signed in next — and Odoo fails the entire read for
    // one unrecognized field name.
    profileProvider.resetState();

    bottomNav.signOutIndex();

    /// Perform logout using SessionService
    await sessionService.logout();

    /// Close dialog
    if (dialogContext != null && dialogContext!.mounted) {
      Navigator.of(dialogContext!).pop();
    }

    /// Navigate to AppEntry (root decides next screen based on session state)
    navigator.pushAndRemoveUntil(
      dynamicRoute(navigator.context, const AppEntry()),
      (route) => false,
    );

    // Shown last, and only once the login flow is on screen: CustomSnackbar
    // clears the queue before showing, so anything that slipped out earlier is
    // replaced by the confirmation rather than the other way round.
    if (context.mounted) {
      CustomSnackbar.showSuccess(context, 'Logged out successfully');
    }
  }
}
