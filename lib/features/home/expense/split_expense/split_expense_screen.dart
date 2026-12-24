import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/provider/split_expense_provider.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/constants.dart';
import '../../../../core/widgets/expense_card.dart';

class SplitExpenseScreen extends StatefulWidget {
  final int id;
  const SplitExpenseScreen({super.key, required this.id});

  @override
  State<SplitExpenseScreen> createState() => _SplitExpenseScreenState();
}

class _SplitExpenseScreenState extends State<SplitExpenseScreen> {
  @override
  void initState() {
    super.initState();
    // Deferred a frame: initialLoading notifies its listeners straight away,
    // which cannot happen while this subtree is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<SplitExpenseProvider>().initialLoading(context, widget.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,

      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
        title: Text(
          "Expense Split Details",
          style: MoboText.h2.copyWith(
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
        ),
      ),
      body: Consumer<SplitExpenseProvider>(
        builder: (context, splitExpenseProvider, child) {
          return Padding(
            padding: MoboPadding.pagePadding,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  splitExpenseProvider.isLoading ||
                          !splitExpenseProvider.hasLoaded
                      ? Column(
                          children: List.generate(
                            6,
                            (_) => const _SplitExpenseCardSkeleton(),
                          ),
                        )
                      : splitExpenseProvider.expenseList.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.only(top: 80),
                          child: Column(
                            children: [
                              HugeIcon(
                                icon: HugeIcons.strokeRoundedPathfinderDivide,
                                size: 48,
                                color: isDark ? Colors.white30 : Colors.black26,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No split expenses found',
                                style: MoboText.h4.copyWith(
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: splitExpenseProvider.expenseList.length,
                          itemBuilder: (context, index) {
                            final expense =
                                splitExpenseProvider.expenseList[index];

                            return expenseCardWidget(
                              context,

                              /// UI DATA
                              name: expense.employeeId.length > 1
                                  ? expense.employeeId[1].toString()
                                  : '',
                              description: expense.name,
                              date: expense.date,
                              paidBy: expense.paymentMode,
                              status: expense.state,
                              amount: expense.totalAmount.toString(),

                              /// FULL MODEL
                              expense: expense,
                            );
                          },
                        ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Mirrors `expenseCardWidget`: description / employee / date on the left, a
/// status chip on the right, then a "Paid by" + amount row.
class _SplitExpenseCardSkeleton extends StatelessWidget {
  const _SplitExpenseCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return ShimmerCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(20),
      borderRadius: BorderRadius.circular(MoboRadius.card),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerLine(width: 150, height: 14),
                    SizedBox(height: 8),
                    ShimmerLine(width: 100, height: 12),
                    SizedBox(height: 6),
                    ShimmerLine(width: 80, height: 12),
                  ],
                ),
              ),
              ShimmerBox(
                height: 28,
                width: 70,
                borderRadius: BorderRadius.circular(MoboRadius.button),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ShimmerLine(width: 90, height: 12),
              ShimmerLine(width: 60, height: 14),
            ],
          ),
        ],
      ),
    );
  }
}
