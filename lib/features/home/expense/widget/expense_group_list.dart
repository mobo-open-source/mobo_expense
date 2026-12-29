import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/constants.dart';
import '../../../../core/widgets/expense_card.dart';
import '../../../../model/expense_group.dart';
import '../../../../provider/expense_provider.dart';
import '../../../../shared/widgets/loaders/app_shimmer.dart';

/// The expense list under an active Group By.
///
/// Section headers carry the server's own count and summed amount from
/// `read_group`, so they describe the whole group rather than the page that
/// happens to be loaded. A section's records are fetched the first time it is
/// opened — grouping by employee across a company would otherwise be one
/// request per employee before anything appeared.
class ExpenseGroupList extends StatelessWidget {
  const ExpenseGroupList({super.key, required this.groups});

  final List<ExpenseGroup> groups;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
      itemCount: groups.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final group = groups[index];

        return Consumer<ExpenseProvider>(
          builder: (context, provider, child) {
            final records = provider.groupRecords[group.key];
            final isLoading = provider.loadingGroups.contains(group.key);

            // A Material, not a coloured DecoratedBox: the tile paints its
            // background and tap splash on the nearest Material, and a box
            // with a fill in between hides both (Flutter asserts on it).
            return Material(
              color: isDark ? Colors.grey[850] : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isDark ? Colors.grey[800]! : Colors.grey.shade200,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                // The divider the tile draws when open lands on top of the
                // first card, which already has its own edge.
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: PageStorageKey<String>(group.key),
                  onExpansionChanged: (expanded) {
                    if (expanded) provider.loadGroupRecords(group);
                  },
                  tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                  childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  // Label and total share the title column so the count badge
                  // centres on the whole tile — the same line as the tile's
                  // expand arrow — instead of sitting level with the label.
                  title: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              group.label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              group.total.toStringAsFixed(2),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.normal,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        // A fixed 28dp circle, so "2" and "10" render as the
                        // same badge; only a 3+ digit count widens it.
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: MoboColor.redColor.withValues(
                            alpha: isDark ? 0.28 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${group.count}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : MoboColor.redColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  children: [
                    if (isLoading)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: ExpenseCardSkeletonList(
                          itemCount: 2,
                          padding: EdgeInsets.zero,
                        ),
                      )
                    else if (records != null && records.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Nothing to show in this group.',
                          style: TextStyle(
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                      )
                    else
                      for (final expense in records ?? const [])
                        // Keyed per expense: the cards carry a fixed
                        // 'details_button' key of their own, which is fine as
                        // separate list items but asserts as duplicate keys
                        // once they are siblings inside one expanded section.
                        KeyedSubtree(
                          key: ValueKey('${group.key}_${expense.id}'),
                          child: expenseCardWidget(
                            context,
                            expense: expense,
                            name: expense.employeeId.length > 1
                                ? expense.employeeId[1].toString()
                                : '',
                            description: expense.name,
                            date: expense.date,
                            paidBy: expense.paymentMode,
                            amount: expense.totalAmount.toString(),
                            status: expense.state,
                          ),
                        ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Shows which field the list is grouped by, next to the filter badge.
class GroupByPill extends StatelessWidget {
  const GroupByPill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onFill = isDark ? Colors.black : Colors.white;

    // The mobo Events Group By pill: 36 tall, 12 side padding, layers icon,
    // 13px w600 label, white fill in dark mode.
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white : Colors.black,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.layers_outlined, size: 16, color: onFill),
          const SizedBox(width: 6),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: onFill,
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton of the card built by `expenseCardWidget`: 20pt padding, title and
/// two grey lines on the left, a status chip on the right, and a
/// "paid by" / amount footer row.
class ExpenseCardSkeleton extends StatelessWidget {
  const ExpenseCardSkeleton({super.key});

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
                    SizedBox(height: 5),
                  ],
                ),
              ),
              ShimmerBox(
                height: 28,
                width: 66,
                borderRadius: BorderRadius.circular(MoboRadius.button),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ShimmerLine(width: 90, height: 12),
              ShimmerLine(width: 56, height: 14),
            ],
          ),
        ],
      ),
    );
  }
}

/// A column/list of [ExpenseCardSkeleton]s. Non-scrolling and shrink-wrapped
/// when [shrinkWrap] is true (for use inside a scroll view).
class ExpenseCardSkeletonList extends StatelessWidget {
  const ExpenseCardSkeletonList({
    super.key,
    this.itemCount = 5,
    this.padding,
    this.shrinkWrap = true,
  });

  final int itemCount;
  final EdgeInsetsGeometry? padding;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    // Own storage bucket: inside an ExpansionTile the list would otherwise
    // read the tile's saved "expanded" flag (a bool) from the shared
    // PageStorage as its scroll offset (a double) and throw while building.
    return PageStorage(
      bucket: PageStorageBucket(),
      child: ListView.builder(
        padding: padding,
        shrinkWrap: shrinkWrap,
        physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
        itemCount: itemCount,
        itemBuilder: (_, _) => const ExpenseCardSkeleton(),
      ),
    );
  }
}

/// Skeleton of a Group By section header: name + count pill, total beneath.
class ExpenseGroupHeaderSkeleton extends StatelessWidget {
  const ExpenseGroupHeaderSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ShimmerCard(
      margin: EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      borderRadius: BorderRadius.all(Radius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ShimmerLine(width: 140, height: 15),
              Spacer(),
              ShimmerLine(width: 28, height: 20),
            ],
          ),
          SizedBox(height: 8),
          ShimmerLine(width: 70, height: 13),
        ],
      ),
    );
  }
}
