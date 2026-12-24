import 'package:flutter/material.dart';
import 'package:upgrader/upgrader.dart';

/// One Upgrader for the whole app, so the store check runs once per launch.
/// No store link is set: it finds the listing from the package ID / bundle ID.
final Upgrader appUpgrader = Upgrader(
  durationUntilAlertAgain: const Duration(days: 3), // "Maybe Later" = 3 days
);

/// Shows an "Update Required" dialog when a newer version is in the store.
/// To force an update, add [Minimum supported app version: x.y.z] to the
/// store description.
class AppUpdateAlert extends UpgradeAlert {
  AppUpdateAlert({super.key, Upgrader? upgrader, super.child})
    : super(
        upgrader: upgrader ?? appUpgrader,
        showIgnore: false,
        barrierDismissible: false,
      );

  @override
  UpgradeAlertState createState() => _AppUpdateAlertState();
}

class _AppUpdateAlertState extends UpgradeAlertState {
  static const Color _primary = Color(0xFFC03355);

  // Back button can't close a forced update.
  @override
  bool onCanPop() => !widget.upgrader.blocked();

  @override
  Widget alertDialog(
    Key? key,
    String title,
    String message,
    String? releaseNotes,
    BuildContext context,
    bool cupertino,
    UpgraderMessages messages,
  ) {
    final forced = widget.upgrader.blocked();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      key: key,
      backgroundColor: isDark ? Colors.grey[900] : Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/ic_launcher.png',
                height: 110,
                width: 110,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Update Required',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'A new version of Mobo is available with improved performance, '
              'bug fixes and new features.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.5,
                color: isDark ? Colors.white70 : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: () => onUserUpdated(context, !forced),
                child: const Text(
                  'Update Now',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (!forced) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => onUserLater(context, true),
                child: const Text(
                  'Maybe Later',
                  style: TextStyle(
                    color: _primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
