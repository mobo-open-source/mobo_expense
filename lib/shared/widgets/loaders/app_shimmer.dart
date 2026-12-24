import 'package:flutter/material.dart';

/// Single source of truth for every shimmer/skeleton colour in the app.
///
/// The `shimmer` package paints its gradient with [BlendMode.srcATop], so the
/// colour of the skeleton shape itself only contributes its alpha. Everything
/// the user actually sees comes from [base] and [highlight], which is why they
/// are resolved from the ambient [Theme] here instead of being hard-coded at
/// each call site.
class AppShimmerColors {
  const AppShimmerColors({
    required this.base,
    required this.highlight,
    required this.surface,
    required this.border,
  });

  /// Resting colour of a skeleton shape.
  final Color base;

  /// Colour of the travelling highlight band.
  final Color highlight;

  /// Card/sheet background a skeleton sits on, when the skeleton draws a real
  /// surface (see [ShimmerCard]) rather than a plain block.
  final Color surface;

  /// Hairline border for those surfaces.
  final Color border;

  /// Light and dark values are the ones the Mobo Field Service app uses for
  /// its skeletons, so both apps shimmer identically.
  static const AppShimmerColors light = AppShimmerColors(
    base: Color(0xFFE8EEF2),
    highlight: Color(0xFFF7FAFC),
    surface: Colors.white,
    border: Color(0xFFE0E0E0),
  );

  static const AppShimmerColors dark = AppShimmerColors(
    base: Color(0xFF2A2A2A),
    highlight: Color(0xFF3A3A3A),
    surface: Color(0xFF303030),
    border: Color(0xFF424242),
  );

  static AppShimmerColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// Marks a subtree as already being swept by an ancestor [AppShimmer], so the
/// skeleton primitives below know not to start a second, competing animation.
class _ShimmerScope extends InheritedWidget {
  const _ShimmerScope({required super.child});

  @override
  bool updateShouldNotify(_ShimmerScope oldWidget) => false;
}

/// Wraps a pure-skeleton subtree in one continuous shimmer sweep.
///
/// Use this around a whole loading screen or list so every placeholder shares a
/// single highlight band travelling across the layout. Skeleton primitives
/// ([ShimmerBox], [ShimmerLine], [ShimmerCircle], [ShimmerCard]) detect the
/// scope and render as plain shapes, letting this widget do the animating.
///
/// Only wrap widgets that are entirely placeholders: the gradient is painted
/// over every non-transparent pixel in the subtree.
class AppShimmer extends StatelessWidget {
  const AppShimmer({
    super.key,
    required this.child,
    this.period = const Duration(milliseconds: 1200),
    this.enabled = true,
  });

  final Widget child;
  final Duration period;

  /// When false the child is returned untouched — handy for toggling a skeleton
  /// off without changing the tree shape.
  final bool enabled;

  /// Whether an [AppShimmer] is already animating above [context].
  static bool isActive(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShimmerScope>() != null;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    if (isActive(context)) return child;

    return _ShimmerSweep(
      period: period,
      colors: AppShimmerColors.of(context),
      child: _ShimmerScope(child: child),
    );
  }
}

/// The sweep itself, identical to the Field Service app's `Shimmer`: a
/// base → highlight → base gradient slid across the child with `srcATop`.
class _ShimmerSweep extends StatefulWidget {
  const _ShimmerSweep({
    required this.child,
    required this.period,
    required this.colors,
  });

  final Widget child;
  final Duration period;
  final AppShimmerColors colors;

  @override
  State<_ShimmerSweep> createState() => _ShimmerSweepState();
}

class _ShimmerSweepState extends State<_ShimmerSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.period)
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.colors.base;
    final highlight = widget.colors.highlight;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => ShaderMask(
        shaderCallback: (rect) => LinearGradient(
          colors: [base, highlight, base],
          stops: const [0.3, 0.5, 0.7],
          begin: const Alignment(-3, 0),
          end: const Alignment(3, 0),
          transform: _SlidingGradientTransform(_controller.value),
        ).createShader(rect),
        blendMode: BlendMode.srcATop,
        child: child,
      ),
      child: widget.child,
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  const _SlidingGradientTransform(this.slidePercent);

  final double slidePercent;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (slidePercent * 2 - 1), 0, 0);
}

/// A shimmering rounded block — the workhorse placeholder.
///
/// Drop-in replacement for `card_loading`'s `CardLoading`: same `height`,
/// `width`, `margin` and `borderRadius` parameters, but theme-aware in both
/// light and dark mode.
class ShimmerBox extends StatelessWidget {
  const ShimmerBox({
    super.key,
    required this.height,
    this.width,
    this.margin,
    this.borderRadius,
    this.shape = BoxShape.rectangle,
  });

  final double height;
  final double? width;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final colors = AppShimmerColors.of(context);

    final box = Container(
      height: height,
      width: width ?? double.infinity,
      margin: margin,
      decoration: BoxDecoration(
        color: colors.base,
        shape: shape,
        borderRadius: shape == BoxShape.circle
            ? null
            : (borderRadius ?? BorderRadius.circular(12)),
      ),
    );

    return AppShimmer(child: box);
  }
}

/// A shimmering text line. Defaults match a body-text row.
class ShimmerLine extends StatelessWidget {
  const ShimmerLine({
    super.key,
    this.width = double.infinity,
    this.height = 14,
    this.margin,
  });

  final double width;
  final double height;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return ShimmerBox(
      height: height,
      width: width,
      margin: margin,
      borderRadius: BorderRadius.circular(height / 2),
    );
  }
}

/// A shimmering circle, for avatars and round icon slots.
class ShimmerCircle extends StatelessWidget {
  const ShimmerCircle({super.key, required this.size, this.margin});

  final double size;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return ShimmerBox(
      height: size,
      width: size,
      margin: margin,
      shape: BoxShape.circle,
    );
  }
}

/// A skeleton that keeps a real card surface (solid, theme-correct) and
/// shimmers only the content blocks inside it.
///
/// Prefer this over a bare [ShimmerBox] when the real widget being waited on is
/// a card with distinct rows — it reads as "a card whose contents are loading"
/// rather than one undifferentiated slab.
class ShimmerCard extends StatelessWidget {
  const ShimmerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.borderRadius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = AppShimmerColors.of(context);
    final radius = borderRadius ?? BorderRadius.circular(14);

    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: radius,
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: Theme.of(context).brightness == Brightness.dark
                  ? 0.2
                  : 0.04,
            ),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: AppShimmer(child: child),
    );
  }
}

/// Standard list-row skeleton: leading square, two/three text lines, and a
/// trailing amount + status pair. Mirrors the shape of the app's expense,
/// category and invoice cards.
class ShimmerListItem extends StatelessWidget {
  const ShimmerListItem({
    super.key,
    this.showLeading = true,
    this.showTrailing = true,
    this.lines = 3,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  });

  final bool showLeading;
  final bool showTrailing;
  final int lines;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return ShimmerCard(
      margin: margin,
      child: Row(
        children: [
          if (showLeading) ...[
            const ShimmerBox(height: 52, width: 52),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ShimmerLine(height: 16),
                if (lines > 1) ...[
                  const SizedBox(height: 10),
                  const ShimmerLine(width: 180, height: 13),
                ],
                if (lines > 2) ...[
                  const SizedBox(height: 8),
                  const ShimmerLine(width: 110, height: 12),
                ],
              ],
            ),
          ),
          if (showTrailing) ...[
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ShimmerBox(
                  height: 22,
                  width: 64,
                  borderRadius: BorderRadius.circular(11),
                ),
                const SizedBox(height: 10),
                const ShimmerLine(width: 80, height: 14),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A non-scrolling column of [ShimmerListItem]s, for use inside an existing
/// scroll view while a list loads.
class ShimmerList extends StatelessWidget {
  const ShimmerList({
    super.key,
    this.itemCount = 6,
    this.showLeading = true,
    this.showTrailing = true,
    this.lines = 3,
    this.padding = EdgeInsets.zero,
    this.itemMargin = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  });

  final int itemCount;
  final bool showLeading;
  final bool showTrailing;
  final int lines;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry itemMargin;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      itemCount: itemCount,
      itemBuilder: (_, __) => ShimmerListItem(
        showLeading: showLeading,
        showTrailing: showTrailing,
        lines: lines,
        margin: itemMargin,
      ),
    );
  }
}

/// Which chart the placeholder should imitate.
enum ShimmerChartType { bar, pie }

/// A chart-shaped placeholder: a title line above either a row of bars or a
/// pie + legend, all on a real card surface.
///
/// Reads as "a chart is loading here" rather than as an undifferentiated grey
/// slab, and keeps the same footprint as the chart it stands in for.
class ShimmerChart extends StatelessWidget {
  const ShimmerChart({
    super.key,
    this.height = 300,
    this.type = ShimmerChartType.bar,
    this.bars = 7,
    this.margin,
    this.borderRadius,
  });

  final double height;
  final ShimmerChartType type;
  final int bars;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;

  /// Fixed bar heights, as a fraction of the plot area. Deliberately constant
  /// rather than random so the skeleton does not re-shuffle on every rebuild.
  static const List<double> _barFactors = [
    0.45,
    0.72,
    0.38,
    0.90,
    0.58,
    0.80,
    0.30,
    0.66,
    0.50,
  ];

  static const double _padding = 16;
  static const double _titleHeight = 16;
  static const double _titleGap = 18;
  static const double _axisGap = 10;
  static const double _axisHeight = 2;

  @override
  Widget build(BuildContext context) {
    /// Plot area left once the card padding, title row and axis are removed.
    final plotHeight =
        (height -
                (_padding * 2) -
                _titleHeight -
                _titleGap -
                _axisGap -
                _axisHeight)
            .clamp(40.0, double.infinity);

    return ShimmerCard(
      margin: margin,
      padding: const EdgeInsets.all(_padding),
      borderRadius: borderRadius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ShimmerLine(width: 160, height: _titleHeight),
          const SizedBox(height: _titleGap),
          SizedBox(
            height: plotHeight,
            child: type == ShimmerChartType.bar
                ? _buildBars(plotHeight)
                : _buildPie(plotHeight),
          ),
          const SizedBox(height: _axisGap),
          const ShimmerLine(height: _axisHeight),
        ],
      ),
    );
  }

  Widget _buildBars(double plotHeight) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(bars, (index) {
        final factor = _barFactors[index % _barFactors.length];
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: ShimmerBox(
              height: plotHeight * factor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(6),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPie(double plotHeight) {
    final diameter = plotHeight.clamp(0.0, 180.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ShimmerCircle(size: diameter),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(4, (index) {
              return Padding(
                padding: EdgeInsets.only(bottom: index == 3 ? 0 : 14),
                child: Row(
                  children: [
                    ShimmerBox(
                      height: 12,
                      width: 12,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: ShimmerLine(height: 11)),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}
