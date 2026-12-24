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

class CompanyCategoryScreen extends StatefulWidget {
  final List<dynamic> categoryReport;

  const CompanyCategoryScreen({super.key, required this.categoryReport});

  @override
  State<CompanyCategoryScreen> createState() => _CompanyCategoryScreenState();
}

class _CompanyCategoryScreenState extends State<CompanyCategoryScreen> {
  /// 0 = Graph, 1 = Pivot
  int screen = 0;

  @override
  Widget build(BuildContext context) {
    final userProvider = context.read<UserProvider>();
    final commonProvider = context.watch<CommonProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    ///  Convert category data once
    final categoryData = widget.categoryReport
        .map(
          (item) => MonthlyAmountModel.fromGroup(
            Map<String, dynamic>.from(item as Map),
            field: 'product_id',
            noneLabel: 'Uncategorised',
            stripBrackets: true,
          ),
        )
        .toList();

    return RefreshIndicator(
      onRefresh: () async {
        await commonProvider.getCompanyWiseCategories();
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
                showDownload: categoryData.isNotEmpty,
                onChanged: (graph) => setState(() => screen = graph ? 0 : 1),
                onDownload: () => createExcel(
                  categoryData,
                  reportName: 'Company_Category_Expense',
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          ///  GRAPH VIEW
          if (!commonProvider.reportsLoading && categoryData.isEmpty)
            const ReportEmptyState(
              title: 'No categories to chart',
              subtitle: 'Company expenses will be grouped by category here.',
            )
          else if (screen == 0)
            ReportGraphSection(
              data: categoryData,
              title: 'Company Category-wise Expense',
              isDark: isDark,
              isLoading: commonProvider.reportsLoading,
            )
          ///  PIVOT VIEW
          else
            PivotWidget(data: categoryData),
        ],
      ),
    );
  }
}
