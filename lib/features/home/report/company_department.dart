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

class CompanyDepartment extends StatefulWidget {
  final List<dynamic> companyDepartment;

  const CompanyDepartment({super.key, required this.companyDepartment});

  @override
  State<CompanyDepartment> createState() => _CompanyDepartmentState();
}

class _CompanyDepartmentState extends State<CompanyDepartment> {
  /// 0 = Graph, 1 = Pivot
  int screen = 0;

  @override
  Widget build(BuildContext context) {
    final userProvider = context.read<UserProvider>();
    final commonProvider = context.watch<CommonProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    ///  Convert department data once
    final departmentData = widget.companyDepartment
        .map(
          (item) => MonthlyAmountModel.fromGroup(
            Map<String, dynamic>.from(item as Map),
            field: 'department_id',
            noneLabel: 'No Department',
          ),
        )
        .toList();

    return RefreshIndicator(
      onRefresh: () async {
        await commonProvider.getCompanyWiseDepartment();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          /// Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ReportViewDropdown(
                isGraph: screen == 0,
                enabled: !commonProvider.reportsLoading,
                showDownload: departmentData.isNotEmpty,
                onChanged: (graph) => setState(() => screen = graph ? 0 : 1),
                onDownload: () => createExcel(
                  departmentData,
                  reportName: 'Department_Expense',
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          /// GRAPH VIEW
          if (!commonProvider.reportsLoading && departmentData.isEmpty)
            const ReportEmptyState(
              title: 'No departments to chart',
              subtitle: 'Company expenses will be grouped by department here.',
            )
          else if (screen == 0)
            ReportGraphSection(
              data: departmentData,
              title: 'All Department Expense',
              isDark: isDark,
              isLoading: commonProvider.reportsLoading,
            )
          /// PIVOT VIEW
          else
            PivotWidget(data: departmentData),
        ],
      ),
    );
  }
}
