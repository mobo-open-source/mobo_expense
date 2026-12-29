import 'package:flutter/material.dart';

/// Screen-size and font-scale helpers.
///
/// Every card and dialog in the app has to survive two axes the layout code
/// cannot see from a design mock: a phone as narrow as 320dp, and a system
/// font scale a user may have pushed to 2x. These helpers keep that handling
/// in one place instead of a hand-tuned magic number per screen.
extension MoboResponsive on BuildContext {
  /// The user's text scale, clamped to the range the layouts are built for.
  ///
  /// Sizes that grow with the text (fixed tile heights, dialog paddings)
  /// multiply by this so the box grows with its contents.
  double get moboTextScale =>
      MediaQuery.textScalerOf(this).scale(100).clamp(100.0, 130.0) / 100;

  double get moboWidth => MediaQuery.sizeOf(this).width;

  /// A phone held in portrait at the small end of the range — the layouts
  /// that break first.
  bool get isCompactWidth => moboWidth < 360;

  bool get isTabletWidth => moboWidth >= 640;
}

/// Caps the system font scale app-wide.
///
/// Android and iOS both let a user request 2x text or more. Honouring that
/// literally shreds every fixed-height card, button and dialog in the app, so
/// the app follows the user's preference up to a point it can actually lay
/// out. Install once, around [MaterialApp]'s child.
class MoboTextScaleClamp extends StatelessWidget {
  final Widget child;
  final double max;

  const MoboTextScaleClamp({super.key, required this.child, this.max = 1.3});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        // Caps growth only — no floor on the low end. A floor here composes
        // with the platform's own text scaler (non-linear on Android 14+) and
        // with framework widgets that clamp again internally, such as the
        // Material date picker's header: nesting two `TextScaler.clamp` calls
        // whose ranges just touch can round to `max <= min` on some devices,
        // which trips Flutter's own `assert(maxScale > minScale)` and crashes
        // `showDatePicker`. Shrinking never overflows a fixed-height layout,
        // only growing past it does, so there is nothing to protect on the
        // low end.
        textScaler: media.textScaler.clamp(maxScaleFactor: max),
      ),
      child: child,
    );
  }
}

/// Grid delegate for the category tiles.
///
/// Like the dashboard stat cards, the tile height is fixed and grows with the
/// font scale rather than tracking the tile width — a square tile on a narrow
/// phone was a few pixels shorter than the avatar + two-line name it holds.
SliverGridDelegateWithFixedCrossAxisCount categoryGridDelegate(
  BuildContext context, {
  double spacing = 12,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final columns = width >= 1000
      ? 4
      : width >= 640
      ? 3
      : 2;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: spacing,
    mainAxisSpacing: spacing,
    mainAxisExtent: 176 * context.moboTextScale,
  );
}
