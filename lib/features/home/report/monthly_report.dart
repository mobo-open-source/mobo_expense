import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../provider/common_provider.dart';
import 'widget/create_exel.dart';
import 'widget/pivot_widget.dart';
import 'widget/report_empty_state.dart';
import 'widget/report_graph_section.dart';
import 'widget/report_view_dropdown.dart';

///  Dropdown Actions
enum ReportAction { graph, pivot, download }

class MonthlyReport extends StatefulWidget {
  const MonthlyReport({super.key});

  @override
  State<MonthlyReport> createState() => _MonthlyReportState();
}

class _MonthlyReportState extends State<MonthlyReport> {
  ReportAction _selectedAction = ReportAction.graph;

  bool get isGraph => _selectedAction == ReportAction.graph;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final commonProvider = context.watch<CommonProvider>();

    return RefreshIndicator(
      onRefresh: () async {
        await commonProvider.getMonthlyBasisReport();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          /// HEADER
          if (commonProvider.reportsLoading)
            Align(
              alignment: Alignment.centerLeft,
              child: ShimmerBox(
                height: 38,
                width: 112,
                borderRadius: BorderRadius.circular(12),
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                ReportViewDropdown(
                  // The key the report tests drive this control by.
                  key: const Key('dropdown ME'),
                  isGraph: isGraph,
                  enabled: !commonProvider.reportsLoading,
                  showDownload: commonProvider.monthlyExpenseList.isNotEmpty,
                  onChanged: (graph) => setState(
                    () => _selectedAction = graph
                        ? ReportAction.graph
                        : ReportAction.pivot,
                  ),
                  onDownload: () => createExcel(
                    commonProvider.monthlyExpenseList,
                    reportName: 'Monthly_Expense',
                  ),
                ),
              ],
            ),

          const SizedBox(height: 20),

          ///  CONTENT
          if (!commonProvider.reportsLoading &&
              commonProvider.monthlyExpenseList.isEmpty)
            const ReportEmptyState(
              title: 'Nothing to report yet',
              subtitle:
                  'Your expenses will be charted here once you have some.',
            )
          else if (isGraph)
            ReportGraphSection(
              data: commonProvider.monthlyExpenseList,
              title: 'Monthly Expense',
              isDark: isDark,
              isLoading: commonProvider.reportsLoading,
            )
          else
            PivotWidget(data: commonProvider.monthlyExpenseList),
        ],
      ),
    );
  }
}
