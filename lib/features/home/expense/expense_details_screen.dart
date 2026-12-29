import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/features/home/expense/payment_slip.dart';
import 'package:mobo_expenses/features/home/expense/split_expense/split_expense_screen.dart';
import 'package:mobo_expenses/features/home/expense/widget/bottom_sheet.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/provider/user_provider.dart';
import 'package:mobo_expenses/services/expense_services.dart';
import 'package:provider/provider.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/constants/constants.dart';
import '../../../core/utils/odoo_version.dart';
import '../edit_expense/edit_expense.dart';
import '../invoice/invoice_screen.dart';
import 'helper/expense_menu_policy.dart';
import 'helper/pop_up_menu_action.dart';

class ExpenseDetailsScreen extends StatefulWidget {
  final Expense expense;
  final Color bgColor;
  final Color statusColor;
  const ExpenseDetailsScreen({
    super.key,
    required this.expense,
    required this.bgColor,
    required this.statusColor,
  });

  @override
  State<ExpenseDetailsScreen> createState() => _ExpenseDetailsScreenState();
}

class _ExpenseDetailsScreenState extends State<ExpenseDetailsScreen> {
  bool isLoading = true;

  String state = "";

  @override
  void initState() {
    /// TODO: implement initState
    super.initState();
    if (widget.expense.state == "approved") {
      initialCalling();
    } else {
      isLoading = false;
    }
  }

  bool _openingEdit = false;

  /// Opens the edit screen straight away.
  ///
  /// This used to wait for the employee's `hr.employee` record (photo
  /// included) before pushing, so the pencil did nothing for as long as that
  /// round trip took — and tapping again pushed a second screen. The edit
  /// screen now loads the employee itself behind its own skeleton; the form
  /// text is filled in here because that needs no server.
  Future<void> _openEdit(CommonProvider commonProvider) async {
    if (_openingEdit) return;
    _openingEdit = true;
    try {
      commonProvider.initial(widget.expense);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EditExpense(currentExpense: widget.expense),
        ),
      );
    } finally {
      _openingEdit = false;
    }
  }

  ///initial calling
  Future<void> initialCalling() async {
    setState(() => isLoading = true);
    final services = ExpenseServices();
    final version = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    ).odooVersion;

    if (OdooVersion.isBelow(version, 19)) {
      final res = await services.gettingState(widget.expense.id);
      state = res;
    }

    if (mounted) {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final userProvider = context.read<UserProvider>();
    final commonProvider = context.read<CommonProvider>();
    final expenseProvider = context.read<ExpenseProvider>();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
        title: Text(
          "Expense Details",
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),

        leading: GestureDetector(
          onTap: () {
            Navigator.pop(context);
          },
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
        ),
        actionsPadding: EdgeInsets.only(right: 20),
        actions: [
          /// action buttons
          /// Odoo 19 only: `split_expense_origin_id` is what links an expense
          /// back to the split it came from, and 17/18 have no such field —
          /// so it is never requested there and this stays empty.
          widget.expense.splitExpense.isEmpty
              ? SizedBox()
              : InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SplitExpenseScreen(
                          id: widget.expense.splitExpense[0],
                        ),
                      ),
                    );
                  },
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedPathfinderDivide,
                    color: isDark ? Colors.white : Colors.grey.shade700,
                  ),
                ),

          SizedBox(width: 25),
          widget.expense.state == 'posted' || widget.expense.state == 'paid'
              ? widget.expense.paymentMode != "own_account"
                    ? InkWell(
                        key: Key("payment_slip"),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  PaymentSlipPage(id: widget.expense.id),
                            ),
                          );
                        },

                        child: InkWell(
                          child: HugeIcon(
                            icon: HugeIcons.strokeRoundedInvoice02,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      )
                    : userProvider.isAdmin
                    ? InkWell(
                        key: Key("invoice"),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  InvoiceScreen(id: widget.expense.id),
                            ),
                          );
                        },

                        child: InkWell(
                          child: HugeIcon(
                            icon: HugeIcons.strokeRoundedInvoice02,
                            color: isDark ? Colors.white : Colors.grey.shade700,
                          ),
                        ),
                      )
                    : SizedBox.shrink()
              : SizedBox.shrink(),

          userProvider.isAdmin
              ? widget.expense.state == 'posted' ||
                        widget.expense.state == 'paid' ||
                        widget.expense.state == 'approved' ||
                        widget.expense.state == 'done'
                    ? SizedBox()
                    : InkWell(
                        onTap: () => _openEdit(commonProvider),
                        child: HugeIcon(
                          icon: HugeIcons.strokeRoundedPencilEdit02,
                          color: isDark
                              ? Colors.white
                              : isDark
                              ? Colors.white
                              : Colors.grey.shade800,
                        ),
                      )
              : widget.expense.state == "draft"
              ? InkWell(
                  key: Key("Edit"),
                  onTap: () => _openEdit(commonProvider),
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedPencilEdit02,
                    color: isDark ? Colors.white : Colors.grey.shade800,
                  ),
                )
              : SizedBox(),

          // One menu for both roles, built from the actions Odoo itself would
          // offer for this expense on this server version. [ExpenseMenuPolicy]
          // holds the rules; this only renders them.
          PopupMenuButton<String>(
            enabled: !isLoading,
            key: Key(userProvider.isAdmin ? "PopupMenuAdmin" : "PopupMenuUser"),
            iconColor: isDark ? Colors.white : Colors.black,
            onSelected: (String value) async {
              gettingSelected(
                value,
                context,
                widget.expense,
                sheetState: state.isEmpty ? null : state,
              );
            },
            color: isDark ? Colors.grey[850] : Colors.white,
            borderRadius: BorderRadius.circular(MoboRadius.card),
            constraints: BoxConstraints(minWidth: 200),
            itemBuilder: (context) {
              final odooMajor = OdooVersion.majorOf(
                expenseProvider.odooVersion,
              );
              final actions = ExpenseMenuPolicy.actionsFor(
                state: widget.expense.state,
                isAdmin: userProvider.isAdmin,
                odooMajor: odooMajor,
                // Only read on 17/18, where it separates an approved report
                // that still has to be posted from one that already is.
                sheetState: state.isEmpty ? null : state,
                productHasCost: widget.expense.productHasCost,
              );

              // Delete is destructive, so it always sits at the bottom of the
              // menu, below the actions that move the expense forward.
              final ordered = [
                ...actions.where((a) => a != ExpenseMenuAction.delete),
                ...actions.where((a) => a == ExpenseMenuAction.delete),
              ];

              return [
                for (final action in ordered)
                  PopupMenuItem<String>(
                    key: expenseMenuItemKey(
                      action,
                      odooMajor: odooMajor,
                      state: widget.expense.state,
                    ),
                    value: action.value,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        HugeIcon(
                          icon: expenseMenuItemIcon(action),
                          color: action == ExpenseMenuAction.delete
                              ? const Color(0xFFE53935)
                              : isDark
                              ? Colors.white
                              : Colors.grey.shade700,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          ExpenseMenuPolicy.labelFor(
                            action,
                            odooMajor: odooMajor,
                          ),
                          style: action == ExpenseMenuAction.delete
                              ? const TextStyle(
                                  color: Color(0xFFE53935),
                                  fontWeight: FontWeight.w500,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
              ];
            },
          ),
        ],
      ),
      backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
      body: Padding(
        padding: MoboPadding.pagePadding,
        child: Column(
          children: [
            isLoading
                ? const Expanded(child: _ExpenseDetailsSkeleton())
                : SingleChildScrollView(
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              MoboRadius.card,
                            ),
                            color: isDark ? Colors.grey[800] : Colors.white,
                            boxShadow: [MoboShadows.soft],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,

                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            widget.expense.name,
                                            style: TextStyle(
                                              fontSize: 23,
                                              color: isDark
                                                  ? Colors.white
                                                  : MoboColor.redColor,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          StatusBadge(
                                            label: widget.expense.state
                                                .replaceAll('_', ' '),
                                            color: widget.statusColor,
                                          ),
                                        ],
                                      ),

                                      Text(
                                        widget.expense.employeeId.length > 1
                                            ? widget.expense.employeeId[1]
                                                  .toString()
                                            : '',
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                SizedBox(height: 5),

                                Row(
                                  children: [
                                    Text(
                                      "${widget.expense.companyId[1].toString()}",
                                      style: TextStyle(
                                        color: Colors.grey.shade700,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),

                                Row(
                                  children: [
                                    Text("Paid : "),
                                    Text(
                                      widget.expense.paymentMode ==
                                              "own_account"
                                          ? " Self paid"
                                          : " company",
                                      style: TextStyle(
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),

                                SizedBox(height: 10),

                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        widget.expense.date,
                                        style: TextStyle(
                                          color: Colors.blue,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ],
        ),
      ),

      // bottomNavigationBar (not bottomSheet): Material 3 caps bottomSheet at
      // 640dp wide, which leaves gaps on both sides on iPad.
      bottomNavigationBar: isLoading
          ? SizedBox.shrink()
          : ExpenseBottomSheet(expense: widget.expense),
    );
  }
}

/// Mirrors the header card of the loaded details screen: title + status chip,
/// employee, company, "Paid :" row and date.
class _ExpenseDetailsSkeleton extends StatelessWidget {
  const _ExpenseDetailsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ShimmerCard(
        padding: const EdgeInsets.all(18),
        borderRadius: BorderRadius.circular(MoboRadius.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const ShimmerLine(width: 170, height: 23),
                ShimmerBox(
                  height: 32,
                  width: 80,
                  borderRadius: BorderRadius.circular(MoboRadius.button),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const ShimmerLine(width: 130, height: 17),
            const SizedBox(height: 10),
            const ShimmerLine(width: 150, height: 14),
            const SizedBox(height: 10),
            const ShimmerLine(width: 110, height: 14),
            const SizedBox(height: 14),
            const ShimmerLine(width: 90, height: 14),
          ],
        ),
      ),
    );
  }
}
