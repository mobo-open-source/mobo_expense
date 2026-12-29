import 'package:flutter/material.dart';

import '../../../core/services/biometric_service.dart';
import '../../../core/services/session_service.dart';
import '../pages/app_lock_screen.dart';

/// Asks for the app lock again when the app comes back from the background.
/// The cold-start lock is AppEntry's.
///
/// The lock screen is laid over the app rather than pushed as a route, so it
/// covers every page and dialog, and whatever was on screen (a half-filled
/// form, a picker waiting for its result) is still there after unlocking.
///
/// Wraps the [MaterialApp]: it has to start observing before the app does, or
/// the Android back button would still pop the pages behind the lock.
class AppLockGuard extends StatefulWidget {
  /// Time away that is forgiven: long enough to copy a code from another app.
  static const Duration gracePeriod = Duration(seconds: 30);

  /// Builds the app. It must pass its `MaterialApp.builder` child through
  /// [lockLayer].
  final Widget Function(Widget Function(Widget child) lockLayer) builder;

  final DateTime Function() clock;
  final Widget Function(VoidCallback onUnlocked) lockScreen;

  const AppLockGuard({
    super.key,
    required this.builder,
    this.clock = DateTime.now,
    this.lockScreen = _defaultLockScreen,
  });

  static Widget _defaultLockScreen(VoidCallback onUnlocked) =>
      AppLockScreen(onAuthenticationSuccess: onUnlocked);

  @override
  State<AppLockGuard> createState() => _AppLockGuardState();
}

class _AppLockGuardState extends State<AppLockGuard>
    with WidgetsBindingObserver {
  final ValueNotifier<bool> _locked = ValueNotifier(false);

  /// When the app was last taken off screen.
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _locked.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      // Not `inactive`: the notification shade, a permission dialog and the
      // biometric prompt itself cause that without the app being left.
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _leftAt ??= widget.clock();
      case AppLifecycleState.resumed:
        _lockIfAwayTooLong();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _lockIfAwayTooLong() async {
    final leftAt = _leftAt;
    _leftAt = null;
    if (leftAt == null) return;

    final away = widget.clock().difference(leftAt);
    // A negative time means the phone's clock was moved back.
    if (!away.isNegative && away < AppLockGuard.gracePeriod) return;

    // AppEntry's lock screen is already asking.
    if (AppLockScreen.isShowing) return;
    if (!await BiometricService.isBiometricEnabled()) return;

    // The device's PIN screen takes the app off screen too. Passing it is not
    // a reason to ask again.
    final authenticatedAt = BiometricService.lastAuthenticatedAt;
    if (authenticatedAt != null && authenticatedAt.isAfter(leftAt)) return;

    if (!mounted || !SessionService.instance.hasValidSession) return;
    _locked.value = true;
  }

  /// Back must not move through the pages hidden behind the lock.
  @override
  Future<bool> didPopRoute() async => _locked.value;

  Widget _lockLayer(Widget child) => ValueListenableBuilder<bool>(
    valueListenable: _locked,
    child: child,
    builder: (_, locked, app) => Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: locked,
          child: Offstage(offstage: locked, child: app),
        ),
        if (locked) widget.lockScreen(() => _locked.value = false),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => widget.builder(_lockLayer);
}
