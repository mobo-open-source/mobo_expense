import 'package:flutter/material.dart';

import '../../../core/constants/constants.dart';
import 'loading_widget.dart';

/// The app has exactly three kinds of loading UI. Picking between them is a
/// question of *what the user is waiting for*, not of taste:
///
/// * [ShimmerBox] and friends (`app_shimmer.dart`) — content whose shape is
///   already known is on its way. Always prefer these for screens and lists.
/// * [AppSpinner] — a small, in-place wait inside a control the user is looking
///   at: a button, a text field, a dropdown.
/// * [AppLoadingDialog] — a write the user just triggered, where the rest of
///   the screen must not be touched until it finishes.
///
/// [AppLoadingView] is the full-screen form of a spinner, for the rare case
/// where the destination's shape is not yet known (app start, auth checks).

/// A compact, in-place spinner. Defaults to the brand colour and a stroke that
/// stays legible at small sizes.
class AppSpinner extends StatelessWidget {
  const AppSpinner({super.key, this.size = 20, this.color, this.strokeWidth});

  final double size;
  final Color? color;
  final double? strokeWidth;

  /// 14px — the size that fits inside a button or a field's suffix slot.
  const AppSpinner.small({super.key, this.color}) : size = 14, strokeWidth = 2;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth ?? (size <= 20 ? 2 : 3),
        valueColor: AlwaysStoppedAnimation<Color>(
          color ?? Theme.of(context).primaryColor,
        ),
      ),
    );
  }
}

/// Full-screen branded loader with an optional caption.
///
/// Use only when the shape of what is coming is genuinely unknown — app start,
/// session validation. If you know you are about to show a dashboard or a list,
/// show that screen's skeleton instead so the handoff has no visible jump.
class AppLoadingView extends StatelessWidget {
  const AppLoadingView({super.key, this.message, this.size = 40});

  final String? message;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: LoadingWidget(
        message: message,
        size: size,
        color: Theme.of(context).primaryColor,
      ),
    );
  }
}

/// The one blocking "we are saving this" dialog.
///
/// Replaces four near-identical implementations that had drifted apart. Every
/// way of opening it is backed by the dialog's own route, and "is it open" is
/// read from that route rather than from a flag kept by hand, so closing it
/// takes down that route and nothing else.
///
/// Prefer [run] for a write: it closes the dialog on every way out, including
/// an exception, which the open-then-close pair cannot promise.
class AppLoadingDialog {
  const AppLoadingDialog._();

  static AppLoadingDialogHandle? _current;

  /// Whether a loading dialog is currently on screen.
  static bool get isOpen => _current?.isOpen ?? false;

  /// Shows the dialog while [task] runs and closes it when [task] finishes —
  /// with a value, or with an error, which is rethrown once the dialog is gone.
  ///
  /// Whatever [task] does, the dialog never outlives it: a spinner that is
  /// still up after the work has failed is the one state the user cannot
  /// recover from without killing the app.
  static Future<T> run<T>(
    BuildContext context, {
    String title = 'Please wait',
    String? message,
    required Future<T> Function() task,
  }) async {
    final handle = showHandled(context, title: title, message: message);
    try {
      return await task();
    } finally {
      handle.dismiss();
    }
  }

  /// Shows the dialog. Returns when it is dismissed via [hide].
  static Future<void> show(
    BuildContext context, {
    String title = 'Please wait',
    String? message,
  }) {
    final open = _current;
    if (open != null && open.isOpen) return open.closed;

    final handle = showHandled(context, title: title, message: message);
    _current = handle;
    return handle.closed;
  }

  /// Shows a loading dialog that is dismissed through the returned handle,
  /// by route, rather than by popping whatever happens to be on top.
  ///
  /// Use this when another route may be pushed above the dialog before it comes
  /// down — a confirmation screen, a second factor prompt — where [hide] would
  /// pop the wrong thing.
  static AppLoadingDialogHandle showHandled(
    BuildContext context, {
    String title = 'Please wait',
    String? message,
  }) {
    final navigator = Navigator.of(context, rootNavigator: true);

    // The route is built here rather than through `showDialog` so the handle
    // holds the route itself. `showDialog` only exposes the dialog's context
    // once its first frame has been built, and a task that finished before
    // that frame had nothing to dismiss — the dialog then appeared afterwards
    // and never went away.
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      builder: (_) => PopScope(
        canPop: false,
        child: _AppLoadingDialogBody(title: title, message: message),
      ),
    );
    navigator.push<void>(route);

    return AppLoadingDialogHandle._(navigator, route);
  }

  /// Dismisses the dialog if one is open. Safe to call unconditionally.
  static void hide([BuildContext? context]) {
    _current?.dismiss();
    _current = null;
  }
}

class _AppLoadingDialogBody extends StatelessWidget {
  const _AppLoadingDialogBody({required this.title, this.message});

  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      backgroundColor: isDark ? Colors.grey[900] : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            /// Brand-tinted circle holding the animation
            Container(
              height: 60,
              width: 60,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? MoboColor.redColor.withValues(alpha: 0.25)
                    : MoboColor.redColor.withAlpha(30),
                shape: BoxShape.circle,
              ),
              child: LoadingWidget(
                color: MoboColor.redColor,
                size: 30,
                variant: LoadingVariant.fourRotatingDots,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: MoboText.h3.copyWith(
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
            if (message != null && message!.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                message!,
                textAlign: TextAlign.center,

                /// The previous implementation hard-coded black54 here, which
                /// was all but invisible on the dark dialog background.
                style: MoboText.nav.copyWith(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Dismisses a dialog opened by [AppLoadingDialog.showHandled]. Calling
/// [dismiss] more than once, or after the route is gone, is a no-op.
class AppLoadingDialogHandle {
  AppLoadingDialogHandle._(this._navigator, this._route);

  final NavigatorState _navigator;
  final DialogRoute<void> _route;

  /// Whether the dialog's route is still in the navigator.
  bool get isOpen => _route.isActive;

  /// Completes once the dialog is gone, however it went.
  Future<void> get closed => _route.popped;

  void dismiss() {
    if (!_route.isActive || !_navigator.mounted) return;

    // The usual case: nothing was pushed over it, so it is a plain pop with
    // the exit animation. Otherwise take this one route out without touching
    // whatever is above it.
    if (_route.isCurrent) {
      _navigator.pop();
    } else {
      _navigator.removeRoute(_route);
    }
  }
}
