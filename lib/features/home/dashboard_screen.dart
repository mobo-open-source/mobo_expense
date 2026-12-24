import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/provider/user_provider.dart';
import 'package:provider/provider.dart';

import '../../core/constants/constants.dart';
import '../../core/widgets/analytic_card.dart';
import '../../core/widgets/barchart_card.dart';
import '../../core/widgets/business_card.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../profile/providers/profile_provider.dart';
import '../review/services/review_service.dart';
import 'package:mobo_expenses/shared/widgets/loaders/dashboard_skeleton.dart';

class DashboardScreen extends StatefulWidget {
  final bool istest;
  const DashboardScreen({super.key, this.istest = false});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.istest) return;

    WidgetsBinding.instance.addPostFrameCallback((_) => _initialLoading());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ReviewService().checkAndShowRating(context);
    });
  }

  Future<void> _initialLoading() async {
    final expense = context.read<ExpenseProvider>();
    final user = context.read<UserProvider>();
    final common = context.read<CommonProvider>();

    try {
      if (!expense.isInitialLoading) {
        return;
      }
      expense.setInitialLoading(true);
      await expense.getOdooVersion(); // local, no request

      // Only what the dashboard itself shows holds the skeleton up, and the
      // two independent requests run together. Everything used to be awaited
      // one after another here, including data no dashboard card reads.
      await Future.wait<dynamic>([
        user.getUserDetails(context) as Future<dynamic>,
        expense.getExpenses(context, user.isAdmin) as Future<dynamic>,
      ]);
    } catch (e) {
      if (mounted) CustomSnackbar.showError(context, e.toString());
    } finally {
      expense.setInitialLoading(false);
      expense.markInitialLoaded();
    }

    _preloadSecondaryData(expense, common, user.isAdmin);
  }

  /// Warms data used by other screens (categories, taxes, journals, the
  /// company category report) after the dashboard is visible. Each of those
  /// screens also loads what it needs itself, so a failure here is not shown;
  /// it is only a head start.
  void _preloadSecondaryData(
    ExpenseProvider expense,
    CommonProvider common,
    bool isAdmin,
  ) {
    Future<void> quietly(Future<void> Function() load) async {
      try {
        await load();
      } catch (_) {}
    }

    quietly(() async => common.getAllCategory(reset: true));
    quietly(() async => common.getFullTax());
    quietly(() async => expense.gettingPurchaseJournal());
    // Company-wide figures are an administrator's report only.
    if (isAdmin) quietly(() async => common.getCompanyWiseCategories());
  }

  @override
  Widget build(BuildContext context) {
    final profileProvider = context.read<ProfileProvider>();
    final userProvider = context.read<UserProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
      body: Consumer<ExpenseProvider>(
        builder: (context, expense, child) {
          if (expense.isInitialLoading) {
            return RefreshIndicator(
              onRefresh: () async {},
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Padding(
                  padding: MoboPadding.pagePadding,
                  child: const DashboardSkeleton(),
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              await expense.getExpenses(context, userProvider.isAdmin);
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Padding(
                padding: MoboPadding.pagePadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    expense.isInitialLoading
                        ? const DashboardBannerSkeleton()
                        : Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                MoboRadius.card,
                              ),
                              color: MoboColor.redColor,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: 15,
                                right: 15,
                                top: 28,
                                bottom: 28,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: SizedBox(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "${userProvider.getGreeting()} ${profileProvider.userData!['name']?.toString() ?? 'Unknown User'}!!!",
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                          ),
                                          Text(
                                            "Manage Your Expense Operation Efficiently",
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w400,
                                                  color: Colors.white,
                                                ),
                                            overflow: TextOverflow.visible,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  profileProvider.userAvatar == null ||
                                          profileProvider.userAvatar!.isEmpty
                                      ? CircleAvatar(
                                          radius: 34,
                                          backgroundColor: isDark
                                              ? Colors.grey[700]
                                              : Colors.grey[300],
                                          child: HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedUserCircle,
                                            size: 30,
                                            color: isDark
                                                ? Colors.grey[500]
                                                : Colors.grey[600],
                                          ),
                                        )
                                      : ClipOval(
                                          child: Image.memory(
                                            profileProvider.userAvatar!,
                                            height: 50,
                                            width: 50,
                                            fit: BoxFit.cover,
                                            errorBuilder:
                                                (context, error, stackTrace) {
                                                  return CircleAvatar(
                                                    radius: 25,
                                                    backgroundColor: isDark
                                                        ? Colors.grey[700]
                                                        : Colors.grey[300],
                                                    child: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedUserCircle,
                                                      size: 30,
                                                      color: isDark
                                                          ? Colors.grey[500]
                                                          : Colors.grey[600],
                                                    ),
                                                  );
                                                },
                                          ),
                                        ),
                                ],
                              ),
                            ),
                          ),

                    const SizedBox(height: 24),

                    userProvider.isLoading
                        ? const Column(
                            children: [
                              AnalyticStripSkeleton(),
                              SizedBox(height: 10),
                              StatCardGridSkeleton(),
                            ],
                          )
                        : userProvider.user == null
                        ? Center(
                            child: Column(
                              children: [
                                SizedBox(height: 200),
                                HugeIcon(
                                  icon: HugeIcons.strokeRoundedLicenseNo,
                                  size: 50,
                                ),
                                SizedBox(height: 40),
                                Text("Employee  not founded"),
                              ],
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Expense Analytics",
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black,
                                    ),
                              ),
                              const SizedBox(height: 16),

                              userProvider.isLoading || expense.isLoading
                                  ? userProvider.isAdmin
                                        ? const AnalyticStripSkeleton()
                                        : const StatCardGridSkeleton()
                                  : userProvider.isAdmin == false
                                  ? GridView(
                                      shrinkWrap: true,
                                      physics: NeverScrollableScrollPhysics(),
                                      gridDelegate: statCardGridDelegate(
                                        context,
                                      ),
                                      children: [
                                        businessCardWidget(
                                          context: context,
                                          title: "Expense",
                                          subtitle: "Total  Expense",
                                          amount: expense.totalExpenses
                                              .toStringAsFixed(2),
                                          icon: HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedInvoice02,
                                            size: 20,
                                            color: Colors.green.shade800,
                                          ),
                                          bgColor: Colors.green.shade100,
                                        ),
                                        businessCardWidget(
                                          context: context,
                                          title: "To Submit",
                                          subtitle: "Drafted Expense",
                                          amount: expense.totalAmountToSubmit
                                              .toStringAsFixed(2),
                                          icon: HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedLicenseDraft,
                                            size: 20,
                                            color: Colors.blue.shade800,
                                          ),
                                          bgColor: Colors.blue.shade100,
                                        ),
                                        businessCardWidget(
                                          context: context,
                                          title: "Waiting Reimbursement",
                                          subtitle: "Approved Expense",
                                          amount: expense.waitingReimbursement
                                              .toStringAsFixed(2),
                                          icon: HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedLoading03,
                                            size: 20,
                                            color: Colors.green.shade800,
                                          ),
                                          bgColor: Colors.green.shade100,
                                        ),

                                        businessCardWidget(
                                          context: context,
                                          title: "Waiting Approval",
                                          subtitle: 'Submitted Expense',
                                          amount: expense.totalApproved
                                              .toString(),
                                          icon: HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedLoading01,
                                            size: 20,
                                            color: Colors.yellow.shade800,
                                          ),
                                          bgColor: Colors.yellow.shade100,
                                          isCurrency: false,
                                        ),
                                        businessCardWidget(
                                          context: context,
                                          title: "Approved",
                                          subtitle: 'Total No. Approved',
                                          amount: expense.totalApprovedMy
                                              .toString(),
                                          icon: HugeIcon(
                                            icon: HugeIcons.strokeRoundedTick02,
                                            size: 20,
                                            color: Colors.green.shade800,
                                          ),
                                          bgColor: Colors.green.shade100,
                                          isCurrency: false,
                                        ),
                                        businessCardWidget(
                                          context: context,
                                          title: "Rejected",
                                          subtitle: 'Total No. Rejected',
                                          amount: expense.totalNoRefused
                                              .toString(),
                                          icon: HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedMultiplicationSign,
                                            size: 20,
                                            color: Colors.red.shade800,
                                          ),
                                          bgColor: Colors.red.shade100,
                                          isCurrency: false,
                                        ),
                                        businessCardWidget(
                                          context: context,
                                          title: "Submitted",
                                          subtitle: 'Total No. Submitted',
                                          amount: expense.totalNoSubmitted
                                              .toString(),
                                          icon: HugeIcon(
                                            icon:
                                                HugeIcons.strokeRoundedUpload04,
                                            size: 20,
                                            color: Colors.blue.shade800,
                                          ),
                                          bgColor: Colors.blue.shade100,
                                          isCurrency: false,
                                        ),
                                        businessCardWidget(
                                          context: context,
                                          title: "Paid",
                                          subtitle: 'Total No. Paid',
                                          amount: expense.totalNoPaid
                                              .toString(),
                                          icon: HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedNotebook02,
                                            size: 20,
                                            color: Colors.blue.shade800,
                                          ),
                                          bgColor: Colors.blue.shade100,
                                          isCurrency: false,
                                        ),
                                      ],
                                    )
                                  : SizedBox(
                                      height: 153,

                                      child: ListView(
                                        shrinkWrap: true,
                                        scrollDirection: Axis.horizontal,
                                        children: [
                                          analyticCardWidget(
                                            title: "Expenses",
                                            amount: expense.totalExpenses
                                                .toStringAsFixed(2),
                                            dollar: true,
                                            color: Colors.green,
                                            sub: "Total Expense",
                                          ),
                                          analyticCardWidget(
                                            title: "To Submit",
                                            amount: expense.totalAmountToSubmit
                                                .toStringAsFixed(2),
                                            dollar: true,
                                            color: Colors.blue,
                                            sub: "Drafted Expense",
                                          ),
                                          analyticCardWidget(
                                            title: "Waiting Reimbursement",
                                            amount: expense.waitingReimbursement
                                                .toStringAsFixed(2),
                                            dollar: true,
                                            color: Colors.cyan,
                                            sub: "Approved Expense",
                                          ),
                                          analyticCardWidget(
                                            title: "Waiting Approval",
                                            amount: expense.totalAmountWaiting
                                                .toStringAsFixed(2),
                                            dollar: true,
                                            color: Colors.orangeAccent,
                                            sub: "Submitted Expense",
                                          ),

                                          analyticCardWidget(
                                            title: "Approved",
                                            amount: expense.totalApprovedMy
                                                .toString(),
                                            dollar: false,
                                            color: Colors.green,
                                            sub: "Total No. Approved",
                                          ),

                                          analyticCardWidget(
                                            title: "Paid",
                                            amount: expense.totalNoPaid
                                                .toString(),
                                            dollar: false,
                                            color: Colors.green,
                                            sub: "Total No. Paid",
                                          ),
                                          analyticCardWidget(
                                            title: "Posted",
                                            amount: expense.totalPosted
                                                .toString(),
                                            dollar: false,
                                            color: Colors.green,
                                            sub: "Total No. Posted",
                                          ),
                                          analyticCardWidget(
                                            title: "Submitted",
                                            amount: expense.totalNoSubmitted
                                                .toString(),
                                            dollar: false,
                                            color: Colors.orangeAccent,
                                            sub: "Total No. submitted",
                                          ),
                                          analyticCardWidget(
                                            title: "Rejected",
                                            amount: expense.totalNoRefused
                                                .toString(),
                                            dollar: false,
                                            color: Colors.red,
                                            sub: "Total No. Rejected",
                                          ),
                                        ],
                                      ),
                                    ),
                              const SizedBox(height: 20),
                              expense.companyExpense.isNotEmpty
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          "Business Overview",
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge
                                              ?.copyWith(
                                                color: isDark
                                                    ? Colors.white
                                                    : Colors.black,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 18,
                                              ),
                                        ),
                                        const SizedBox(height: 12),
                                        expense.isLoading
                                            ? const StatCardGridSkeleton()
                                            : GridView(
                                                shrinkWrap: true,
                                                physics:
                                                    NeverScrollableScrollPhysics(),
                                                gridDelegate:
                                                    statCardGridDelegate(
                                                      context,
                                                    ),
                                                children: [
                                                  businessCardWidget(
                                                    context: context,
                                                    title: "Expense",
                                                    subtitle:
                                                        "Total Company Expense",
                                                    amount: expense
                                                        .totalCompanyExpense
                                                        .toStringAsFixed(2),
                                                    icon: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedOffice,
                                                      size: 20,
                                                      color: Colors.green,
                                                    ),
                                                    bgColor: Colors
                                                        .lightGreen
                                                        .shade100,
                                                  ),
                                                  businessCardWidget(
                                                    context: context,
                                                    title: "Rejected",
                                                    subtitle:
                                                        "Total No.Rejected By Company",
                                                    amount: expense
                                                        .totalCompanyRefused
                                                        .toString(),
                                                    icon: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedCancelCircle,
                                                      size: 20,
                                                      color: Colors.red,
                                                    ),
                                                    bgColor:
                                                        Colors.red.shade100,
                                                    isCurrency: false,
                                                  ),
                                                  businessCardWidget(
                                                    context: context,
                                                    title: "Pending",
                                                    subtitle:
                                                        "Total No. pending Approvals",
                                                    amount: expense
                                                        .pendingApprovalNo
                                                        .toString(),
                                                    icon: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedLoading01,
                                                      size: 20,
                                                      color: Colors.blue,
                                                    ),
                                                    bgColor:
                                                        Colors.blue.shade100,
                                                    isCurrency: false,
                                                  ),

                                                  businessCardWidget(
                                                    context: context,
                                                    title: "Approved",
                                                    subtitle:
                                                        'Total No. Approved',
                                                    amount: expense
                                                        .totalApproved
                                                        .toString(),
                                                    icon: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedTick02,
                                                      size: 20,
                                                      color: Colors.green,
                                                    ),
                                                    bgColor:
                                                        Colors.green.shade100,
                                                    isCurrency: false,
                                                  ),
                                                ],
                                              ),

                                        const SizedBox(height: 24),
                                        Text(
                                          "Analytics & Insights",
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge
                                              ?.copyWith(
                                                color: isDark
                                                    ? Colors.white
                                                    : Colors.black,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 18,
                                              ),
                                        ),
                                        const SizedBox(height: 16),

                                        barChartCard(
                                          expense.departmentExpense,
                                          context,
                                        ),
                                      ],
                                    )
                                  : userProvider.isAdmin
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          "Business Overview",
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge
                                              ?.copyWith(
                                                color: isDark
                                                    ? Colors.white
                                                    : Colors.black,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 18,
                                              ),
                                        ),
                                        const SizedBox(height: 12),
                                        expense.isLoading
                                            ? const StatCardGridSkeleton()
                                            : GridView(
                                                shrinkWrap: true,
                                                physics:
                                                    NeverScrollableScrollPhysics(),
                                                gridDelegate:
                                                    statCardGridDelegate(
                                                      context,
                                                    ),
                                                children: [
                                                  businessCardWidget(
                                                    context: context,
                                                    title: "Expense",
                                                    subtitle:
                                                        "Total Company Expense",
                                                    amount: expense
                                                        .totalCompanyExpense
                                                        .toStringAsFixed(2),
                                                    icon: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedOffice,
                                                      size: 20,
                                                      color: Colors.green,
                                                    ),
                                                    bgColor: Colors
                                                        .lightGreen
                                                        .shade100,
                                                  ),
                                                  businessCardWidget(
                                                    context: context,
                                                    title: "Rejected",
                                                    subtitle:
                                                        "Total No.Rejected By Company",
                                                    amount: expense
                                                        .totalCompanyRefused
                                                        .toString(),
                                                    icon: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedCancelCircle,
                                                      size: 20,
                                                      color: Colors.red,
                                                    ),
                                                    bgColor:
                                                        Colors.red.shade100,
                                                    isCurrency: false,
                                                  ),
                                                  businessCardWidget(
                                                    context: context,
                                                    title: "Pending",
                                                    subtitle:
                                                        "Total No. pending Approvals",
                                                    amount: expense
                                                        .pendingApprovalNo
                                                        .toString(),
                                                    icon: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedLoading01,
                                                      size: 20,
                                                      color: Colors.blue,
                                                    ),
                                                    bgColor:
                                                        Colors.blue.shade100,
                                                    isCurrency: false,
                                                  ),

                                                  businessCardWidget(
                                                    context: context,
                                                    title: "Approved",
                                                    subtitle:
                                                        'Total No. Approved',
                                                    amount: expense
                                                        .totalApproved
                                                        .toString(),
                                                    icon: HugeIcon(
                                                      icon: HugeIcons
                                                          .strokeRoundedTick02,
                                                      size: 20,
                                                      color: Colors.green,
                                                    ),
                                                    bgColor:
                                                        Colors.green.shade100,
                                                    isCurrency: false,
                                                  ),
                                                ],
                                              ),

                                        const SizedBox(height: 24),
                                        Text(
                                          "Analytics & Insights",
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge
                                              ?.copyWith(
                                                color: isDark
                                                    ? Colors.white
                                                    : Colors.black,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 18,
                                              ),
                                        ),
                                        const SizedBox(height: 16),

                                        barChartCard(
                                          expense.departmentExpense,
                                          context,
                                        ),
                                      ],
                                    )
                                  : SizedBox.shrink(),
                              // Just enough to scroll the last card clear of the
                              // floating button: the button reaches 72 above the
                              // bar; with the page's 20 this leaves a 12 gap.
                              const SizedBox(height: 64),
                            ],
                          ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
