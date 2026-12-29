import 'package:flutter/material.dart';

import '../../../../core/constants/constants.dart';
import '../../../../core/widgets/simple_card.dart';
import '../../../../model/montly_expense_model.dart';
import '../../../../shared/widgets/loaders/app_shimmer.dart';
import 'barchart_expense.dart';
import 'pei_chart.dart';

/// The Graph tab's content on every report screen: a bar-chart card, a fixed
/// gap, then a titled pie-chart card below it.
///
/// This had been copy-pasted into all seven report screens and drifted: four
/// screens wrapped both cards in an extra `Padding` that neither one needs —
/// `barChartExpense` and `simpleCardWidget` already supply their own margin
/// and internal padding, so that wrapper only pushed those four screens'
/// charts in by an amount the other three didn't have — one screen used a
/// pie heading font size of 19 instead of 18, and five were missing the gap
/// between that heading and the chart that the other two had. One shared
/// section, used identically everywhere, is what actually keeps a layout
/// like this consistent — copy-pasting it seven times is how it drifted in
/// the first place.
class ReportGraphSection extends StatelessWidget {
  const ReportGraphSection({
    super.key,
    required this.data,
    required this.title,
    required this.isDark,
    required this.isLoading,
  });

  final List<MonthlyAmountModel> data;

  /// Used for both the bar chart's own heading and the pie card's — the two
  /// used to read differently on some screens ("Employees Expense" above the
  /// bars, "Employees-wise report" above the pie) for no reason tied to the
  /// data itself.
  final String title;

  final bool isDark;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const AppShimmer(
        child: Column(
          children: [
            _BarCardSkeleton(),
            SizedBox(height: 20),
            _PieCardSkeleton(),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        barChartExpense(data, title, isDark),
        const SizedBox(height: 20),
        simpleCardWidget(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 10),
              PieChartWidget(data: data),
            ],
          ),
        ),
      ],
    );
  }
}

BoxDecoration _cardDecoration(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: isDark ? AppShimmerColors.dark.surface : Colors.white,
    borderRadius: BorderRadius.circular(MoboRadius.card),
    boxShadow: [MoboShadows.soft],
  );
}

/// Mirrors `barChartExpense`: 300px card, title, y-axis labels, bars and an
/// x-axis label row.
class _BarCardSkeleton extends StatelessWidget {
  const _BarCardSkeleton();

  static const _factors = [0.45, 0.72, 0.38, 0.9, 0.58, 0.8, 0.3];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 300,
      padding: const EdgeInsets.fromLTRB(20, 20, 10, 10),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ShimmerLine(width: 150, height: 18),
          const SizedBox(height: 20),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // y-axis labels
                SizedBox(
                  width: 30,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 40, right: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(
                        5,
                        (_) => const ShimmerLine(height: 8),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, c) => Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: _factors
                                .map(
                                  (f) => Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: ShimmerBox(
                                        height: c.maxHeight * f,
                                        borderRadius:
                                            const BorderRadius.vertical(
                                              top: Radius.circular(4),
                                            ),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ),
                      const ShimmerLine(height: 2),
                      // x-axis labels
                      SizedBox(
                        height: 38,
                        child: Row(
                          children: _factors
                              .map(
                                (_) => const Expanded(
                                  child: Center(
                                    child: ShimmerLine(width: 26, height: 8),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Mirrors the pie card: heading, square pie, wrapped legend.
class _PieCardSkeleton extends StatelessWidget {
  const _PieCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: MoboPadding.pagePadding,
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ShimmerLine(width: 150, height: 18),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 1,
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.8,
                heightFactor: 0.8,
                child: const ShimmerBox(
                  height: double.infinity,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: List.generate(
              6,
              (_) => const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ShimmerCircle(size: 12),
                  SizedBox(width: 6),
                  ShimmerLine(width: 44, height: 11),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
