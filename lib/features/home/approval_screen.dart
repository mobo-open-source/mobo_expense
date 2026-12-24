import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/constants.dart';
import '../../core/widgets/expense_card.dart';
import 'expense/widget/expense_group_list.dart';
import '../../shared/widgets/pagination/pagination_controls.dart';
import '../../provider/expense_provider.dart';
import '../../shared/widgets/empty_state.dart';

class ApprovalScreen extends StatefulWidget {
  const ApprovalScreen({super.key});

  @override
  State<ApprovalScreen> createState() => _ApprovalScreenState();
}

class _ApprovalScreenState extends State<ApprovalScreen> {
  @override
  void initState() {
    /// TODO: implement initState
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => initialLoading());
  }

  @override
  Widget build(BuildContext context) {
    final expenseProvider = context.watch<ExpenseProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
        // This screen sits inside HomeScreen, which already draws the title
        // bar. Its own app bar exists only to carry the heading and pagination
        // below, so the toolbar is collapsed — at its default height it
        // reserved an empty row and pushed the list a toolbar's worth down.
        toolbarHeight: 0,
        automaticallyImplyLeading: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          // Tall enough for the heading row it holds; it was 10, so the row
          // had to overflow its own slot to be seen.
          preferredSize: const Size.fromHeight(44),
          child: Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Column(
              children: [
                Row(
                  // Just the pager now, kept at the right edge.
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    PaginationControls(
                      totalRecords: expenseProvider.totalRecordsApproval,
                      pageSize: expenseProvider.pageSizeApproval,
                      canGoToPreviousPage:
                          expenseProvider.canGoPreviousApproval,
                      canGoToNextPage: expenseProvider.canGoNextApproval,
                      onPreviousPage: () =>
                          expenseProvider.previousPageApproval(
                            isAdmin: true,
                            isApproved: true,
                          ),
                      onNextPage: () => expenseProvider.nextPageApproval(
                        admin: true,
                        isApproved: true,
                      ),
                      paginationText: expenseProvider.paginationTextApproval,
                      isDark: isDark,
                      theme: Theme.of(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await expenseProvider.loadExpensesApproval(
            isApproved: true,
            admin: true,
            reset: true,
          );
        },
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Padding(
              padding: MoboPadding.pagePadding,
              child: Column(
                children: [
                  expenseProvider.isLoading ||
                          !expenseProvider.hasLoadedApprovals
                      ? const ExpenseCardSkeletonList()
                      : expenseProvider.approvalExpense.isEmpty
                      ? SizedBox(
                          // Fills the visible body so the illustration and text
                          // sit in the middle of the screen, both ways.
                          width: double.infinity,
                          height:
                              (constraints.maxHeight -
                                      MoboPadding.pagePadding.vertical)
                                  .clamp(0.0, double.infinity),
                          child: Center(
                            child: EmptyState(
                              // EmptyState rather than a bare Lottie: it falls
                              // back to an icon when the animation cannot be
                              // decoded, instead of throwing mid-build and
                              // leaving the page blank.
                              lottieAsset: 'assets/lotties/empty ghost.json',
                              icon: Icons.fact_check_outlined,
                              title: expenseProvider.approvalLoadError != null
                                  ? 'Could not load approvals'
                                  : 'Nothing to approve',
                              subtitle:
                                  expenseProvider.approvalLoadError ??
                                  'Expenses waiting for your approval will show '
                                      'up here.',
                              actionLabel:
                                  expenseProvider.approvalLoadError != null
                                  ? 'Retry'
                                  : null,
                              onAction:
                                  expenseProvider.approvalLoadError != null
                                  ? () => expenseProvider.loadExpensesApproval(
                                      isApproved: true,
                                      admin: true,
                                      reset: true,
                                    )
                                  : null,
                            ),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          physics: NeverScrollableScrollPhysics(),
                          itemCount: expenseProvider.approvalExpense.length,
                          itemBuilder: (context, index) {
                            final singleItems =
                                expenseProvider.approvalExpense[index];

                            return expenseCardWidget(
                              context,
                              expense: singleItems,
                              // Odoo 20 no longer requires an employee on an expense.
                              name: singleItems.employeeId.length > 1
                                  ? singleItems.employeeId[1].toString()
                                  : '',
                              description: singleItems.name,
                              date: singleItems.date,
                              paidBy: singleItems.paymentMode,
                              amount: singleItems.totalAmount.toString(),
                              status: singleItems.state,
                            );
                          },
                        ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  ///initial loading

  Future initialLoading() async {
    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );

    if (expenseProvider.approvalExpense.isEmpty) {
      await expenseProvider.loadExpensesApproval(
        isApproved: true,
        admin: true,
        reset: true,
      );
    }
  }
}
