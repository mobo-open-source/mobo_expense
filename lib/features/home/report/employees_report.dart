import 'package:flutter/material.dart';
import 'package:mobo_expenses/features/home/report/widget/create_exel.dart';
import 'package:mobo_expenses/features/home/report/widget/pivot_widget.dart';
import 'package:provider/provider.dart';
import '../../../model/montly_expense_model.dart';
import '../../../provider/common_provider.dart';
import '../../../provider/user_provider.dart';
import 'widget/report_empty_state.dart';
import 'widget/report_graph_section.dart';
import 'widget/report_view_dropdown.dart';

class EmployeesReport extends StatefulWidget {
  final List<dynamic> companyEmployeeReport;
  const EmployeesReport({super.key, required this.companyEmployeeReport});

  @override
  State<EmployeesReport> createState() => _EmployeesReportState();
}

class _EmployeesReportState extends State<EmployeesReport> {
  /// 0 = Graph, 1 = Pivot
  int screen = 0;

  @override
  Widget build(BuildContext context) {
    final userProvider = context.read<UserProvider>();
    final commonProvider = context.watch<CommonProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    /// Convert employee data once
    final employeeData = widget.companyEmployeeReport
        .map(
          (item) => MonthlyAmountModel.fromGroup(
            Map<String, dynamic>.from(item as Map),
            field: 'employee_id',
            noneLabel: 'No Employee',
          ),
        )
        .toList();

    return RefreshIndicator(
      onRefresh: () async {
        await commonProvider.getCompanyEmployees();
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
                showDownload: employeeData.isNotEmpty,
                onChanged: (graph) => setState(() => screen = graph ? 0 : 1),
                onDownload: () =>
                    createExcel(employeeData, reportName: 'Employee_Expense'),
              ),
            ],
          ),

          const SizedBox(height: 20),

          /// GRAPH VIEW
          if (!commonProvider.reportsLoading && employeeData.isEmpty)
            const ReportEmptyState(
              title: 'No employees to chart',
              subtitle: 'Company expenses will be grouped by employee here.',
            )
          else if (screen == 0)
            ReportGraphSection(
              data: employeeData,
              title: 'Employees Expense',
              isDark: isDark,
              isLoading: commonProvider.reportsLoading,
            )
          ///  PIVOT VIEW
          else
            PivotWidget(data: employeeData),
        ],
      ),
    );
  }
}
