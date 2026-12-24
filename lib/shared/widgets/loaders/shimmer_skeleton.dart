import 'package:flutter/material.dart';

import 'app_shimmer.dart';

/// Compatibility layer for the original hand-rolled skeleton widgets.
///
/// These used to carry their own copy of the shimmer palette, which drifted
/// from the rest of the app (and from dark mode). They now forward to the
/// primitives in [app_shimmer.dart] so there is exactly one set of colours and
/// one animation timing in the codebase.
///
/// Prefer [AppShimmer], [ShimmerBox] and [ShimmerLine] in new code.
@Deprecated('Use AppShimmer from app_shimmer.dart instead.')
class Shimmer extends StatelessWidget {
  const Shimmer({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1200),
  });

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) =>
      AppShimmer(period: duration, child: child);
}

/// A shimmering rounded block. Prefer [ShimmerBox].
@Deprecated('Use ShimmerBox from app_shimmer.dart instead.')
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    required this.height,
    required this.width,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
  });

  final double height;
  final double width;
  final BorderRadiusGeometry borderRadius;

  @override
  Widget build(BuildContext context) {
    return ShimmerBox(
      height: height,
      width: width,
      borderRadius: borderRadius is BorderRadius
          ? borderRadius as BorderRadius
          : BorderRadius.circular(8),
    );
  }
}

/// A shimmering text line. Prefer [ShimmerLine].
@Deprecated('Use ShimmerLine from app_shimmer.dart instead.')
class SkeletonLine extends StatelessWidget {
  const SkeletonLine({
    super.key,
    this.width = double.infinity,
    this.height = 14,
  });

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) =>
      ShimmerLine(width: width, height: height);
}
