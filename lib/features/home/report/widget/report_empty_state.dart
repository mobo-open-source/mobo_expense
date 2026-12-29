import 'package:flutter/material.dart';

import '../../../../shared/widgets/empty_state.dart';

/// Shown in place of a report's charts when the query came back with nothing.
///
/// Every report tab used to hand its empty list straight to the chart widgets,
/// which drew an empty axis with no explanation — indistinguishable from a
/// chart that had failed to load.
class ReportEmptyState extends StatelessWidget {
  const ReportEmptyState({
    super.key,
    this.title = 'Nothing to report yet',
    this.subtitle = 'Expenses will appear here once there are some to measure.',
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: EmptyState(
        lottieAsset: 'assets/lotties/empty ghost.json',
        icon: Icons.bar_chart_outlined,
        title: title,
        subtitle: subtitle,
      ),
    );
  }
}
