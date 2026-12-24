import 'package:flutter/material.dart';

import 'app_shimmer.dart';
import '../../../core/constants/constants.dart';
import '../../../core/widgets/business_card.dart';

/// A skeleton card as the Field Service app draws it: a solid, theme-correct
/// surface with a hairline border and soft shadow that does not shimmer, with
/// the content bones sweeping inside it.
class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.width,
    this.height,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final colors = AppShimmerColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: width ?? double.infinity,
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(MoboRadius.card),
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: AppShimmer(child: child),
    );
  }
}

class _Bone extends StatelessWidget {
  const _Bone({this.width, this.height, this.radius = 6});

  final double? width;
  final double? height;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final base = AppShimmerColors.of(context).base;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Skeleton of the greeting banner, tinted like the Field Service one: a
/// primary-tinted surface with two text lines and the avatar circle.
class _BannerBones extends StatelessWidget {
  const _BannerBones();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF2E1A22) : const Color(0xFFC8788E);
    final block = isDark ? const Color(0xFF3D2530) : const Color(0xFFD4909F);

    Widget bone(double w, double h, {bool circle = false}) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: block,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(6),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(MoboRadius.card),
      child: AppShimmer(
        child: Container(
          width: double.infinity,
          color: cardBg,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 28),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bone(190, 18),
                    const SizedBox(height: 10),
                    bone(230, 13),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              bone(68, 68, circle: true),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Expense Analytics" / "Business Overview" style heading.
class _TitleBone extends StatelessWidget {
  const _TitleBone({this.width = 150});

  final double width;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: AppShimmer(child: _Bone(width: width, height: 18)),
  );
}

/// Mirrors `businessCardWidget`: 14px padding, amount / title / subtitle lines
/// on the left and a 36px rounded icon tile on the right.
class _StatCardBones extends StatelessWidget {
  const _StatCardBones();

  @override
  Widget build(BuildContext context) {
    return _SkeletonCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Bone(width: 70, height: 22),
                SizedBox(height: 8),
                _Bone(width: 95, height: 13),
                SizedBox(height: 6),
                _Bone(width: 80, height: 9),
              ],
            ),
          ),
          SizedBox(width: 8),
          _Bone(width: 36, height: 36, radius: 12),
        ],
      ),
    );
  }
}

class _StatGridBones extends StatelessWidget {
  const _StatGridBones({this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: statCardGridDelegate(context),
      itemCount: count,
      itemBuilder: (_, __) => const _StatCardBones(),
    );
  }
}

/// Mirrors `analyticCardWidget`: 250 wide, 20px padding, title / amount /
/// caption lines and the 60x3 accent bar, inside a 165px high strip.
class _AnalyticStripBones extends StatelessWidget {
  const _AnalyticStripBones({this.count = 5});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 153,
      child: ListView.builder(
        padding: EdgeInsets.zero,
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        itemBuilder: (_, __) => Padding(
          padding: const EdgeInsets.only(right: 16, top: 4, bottom: 4),
          child: _SkeletonCard(
            width: 250,
            padding: const EdgeInsets.fromLTRB(20, 17, 20, 20),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _Bone(width: 110, height: 14),
                _Bone(width: 90, height: 24),
                _Bone(width: 130, height: 12),
                _Bone(width: 60, height: 3, radius: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Mirrors `barChartCard`: 300px card, small caption, then a row of bars that
/// sit on a shared baseline.
class _ChartCardBones extends StatelessWidget {
  const _ChartCardBones();

  static const _bars = [0.55, 0.85, 0.4, 0.7, 0.3, 0.6];

  @override
  Widget build(BuildContext context) {
    return _SkeletonCard(
      height: 300,
      padding: const EdgeInsets.fromLTRB(20, 20, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Bone(width: 130, height: 14),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final f in _bars)
                    _Bone(width: 22, height: (c.maxHeight - 40) * f, radius: 4),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Align(
            alignment: Alignment.centerLeft,
            child: _Bone(width: 220, height: 10),
          ),
        ],
      ),
    );
  }
}

/// Placeholder for the whole dashboard: greeting banner, analytics strip,
/// business-overview stat grid and the department chart, with the same
/// paddings, gaps and card sizes as the real screen.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BannerBones(),
        SizedBox(height: 24),
        _TitleBone(width: 150),
        SizedBox(height: 16),
        _AnalyticStripBones(),
        SizedBox(height: 20),
        _TitleBone(width: 140),
        SizedBox(height: 16),
        _StatGridBones(),
        SizedBox(height: 24),
        _TitleBone(width: 170),
        SizedBox(height: 16),
        _ChartCardBones(),
      ],
    );
  }
}

/// Greeting banner placeholder, for use while the banner alone is loading.
class DashboardBannerSkeleton extends StatelessWidget {
  const DashboardBannerSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const _BannerBones();
}

/// Stat-card grid placeholder (same delegate and card shape as the real grid).
class StatCardGridSkeleton extends StatelessWidget {
  const StatCardGridSkeleton({super.key, this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) => _StatGridBones(count: count);
}

/// Horizontal analytics-card strip placeholder.
class AnalyticStripSkeleton extends StatelessWidget {
  const AnalyticStripSkeleton({super.key, this.count = 5});

  final int count;

  @override
  Widget build(BuildContext context) => _AnalyticStripBones(count: count);
}
