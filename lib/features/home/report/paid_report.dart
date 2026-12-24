import 'package:flutter/material.dart';
import 'package:mobo_expenses/features/home/report/widget/create_exel.dart';
import 'package:mobo_expenses/features/home/report/widget/pivot_widget.dart';
import 'package:provider/provider.dart';
import '../../../provider/common_provider.dart';
import 'widget/report_empty_state.dart';
import 'widget/report_graph_section.dart';
import 'widget/report_view_dropdown.dart';

class PaidReport extends StatefulWidget {
  const PaidReport({super.key});

  @override
  State<PaidReport> createState() => _PaidReportState();
}

class _PaidReportState extends State<PaidReport> {
  /// 0 = Graph, 1 = Pivot
  int screen = 0;

  @override
  Widget build(BuildContext context) {
    final commonProvider = context.watch<CommonProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RefreshIndicator(
      onRefresh: () async {
        await commonProvider.getPaidExpenseReport();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ///  Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ReportViewDropdown(
                isGraph: screen == 0,
                enabled: !commonProvider.reportsLoading,
                showDownload: commonProvider.paidExpenseList.isNotEmpty,
                onChanged: (graph) => setState(() => screen = graph ? 0 : 1),
                onDownload: () => createExcel(
                  commonProvider.paidExpenseList,
                  reportName: 'Paid_Expense',
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          ///  GRAPH VIEW
          if (!commonProvider.reportsLoading &&
              commonProvider.paidExpenseList.isEmpty)
            const ReportEmptyState(
              title: 'No reimbursements yet',
              subtitle: 'Expenses show up here once they have been reimbursed.',
            )
          else if (screen == 0)
            ReportGraphSection(
              data: commonProvider.paidExpenseList,
              title: 'Reimbursement Expense',
              isDark: isDark,
              isLoading: commonProvider.reportsLoading,
            )
          ///  PIVOT VIEW
          else
            PivotWidget(data: commonProvider.paidExpenseList),
        ],
      ),
    );
  }
}
