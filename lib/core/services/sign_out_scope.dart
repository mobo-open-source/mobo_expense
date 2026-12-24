import 'dart:async';

/// Marks the window during which the app is tearing a session down.
///
/// Signing out clears the session while screens behind the logout dialog may
/// still have requests in flight — a dashboard refresh, a profile fetch. Those
/// requests fail the moment the session goes, and their catch blocks report the
/// failure through the app-level [ScaffoldMessenger], which by then is showing
/// the login screen. The result is a raw server error sliding up over a login
/// form the user has just legitimately arrived at.
///
/// Error and warning reporting is suppressed while this scope is open, so a
/// clean logout stays clean. Success messages — the "Logged out successfully"
/// confirmation — still show.
class SignOutScope {
  const SignOutScope._();

  static bool _isSigningOut = false;
  static Timer? _grace;

  /// True while a sign-out is in progress, or just finished.
  static bool get isSigningOut => _isSigningOut;

  /// Opens the scope. Called from the one place every logout path funnels
  /// through, so this covers the settings screen, the account switcher, the
  /// OTP flow and the access-denied sign-out alike.
  ///
  /// The scope closes on its own after [graceperiod], because the failures it
  /// exists to swallow arrive slightly *after* the session is cleared — there
  /// is no single event that marks the last of them.
  static void begin({Duration graceperiod = const Duration(seconds: 5)}) {
    _isSigningOut = true;
    _grace?.cancel();
    _grace = Timer(graceperiod, end);
  }

  /// Closes the scope early — on a successful sign-in, where real errors have
  /// to be visible again immediately.
  static void end() {
    _grace?.cancel();
    _grace = null;
    _isSigningOut = false;
  }
}
