import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../provider/common_provider.dart';
import 'widget/create_exel.dart';
import 'widget/pivot_widget.dart';
import 'widget/report_empty_state.dart';
import 'widget/report_graph_section.dart';
import 'widget/report_view_dropdown.dart';

///  Dropdown actions
enum ReportAction { graph, pivot, download }

class CompanyReportScreen extends StatefulWidget {
  const CompanyReportScreen({super.key});

  @override
  State<CompanyReportScreen> createState() => _CompanyReportScreenState();
}

class _CompanyReportScreenState extends State<CompanyReportScreen> {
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
          ///  HEADER
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              ReportViewDropdown(
                isGraph: isGraph,
                enabled: !commonProvider.reportsLoading,
                showDownload: commonProvider.companyMonthlyExpense.isNotEmpty,
                onChanged: (graph) => setState(
                  () => _selectedAction = graph
                      ? ReportAction.graph
                      : ReportAction.pivot,
                ),
                onDownload: () => createExcel(
                  commonProvider.companyMonthlyExpense,
                  reportName: 'Company_Monthly_Expense',
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          /// CONTENT
          if (!commonProvider.reportsLoading &&
              commonProvider.companyMonthlyExpense.isEmpty)
            const ReportEmptyState(
              title: 'Nothing to report yet',
              subtitle:
                  'Company expenses will be charted here once there are some.',
            )
          else if (isGraph)
            ReportGraphSection(
              data: commonProvider.companyMonthlyExpense,
              title: 'Company Monthly Expense',
              isDark: isDark,
              isLoading: commonProvider.reportsLoading,
            )
          else
            PivotWidget(data: commonProvider.companyMonthlyExpense),
        ],
      ),
    );
  }
}
