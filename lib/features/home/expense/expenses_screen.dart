import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobo_expenses/features/home/expense/widget/active_filter_badge.dart';
import 'package:mobo_expenses/features/home/expense/widget/expense_filter_sheet.dart';
import 'package:mobo_expenses/features/home/expense/widget/expense_group_list.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/provider/user_provider.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/constants.dart';
import '../../../core/widgets/expense_card.dart';
import '../../../shared/widgets/list_empty_state.dart';
import 'helper/expense_search_catalog.dart';
import '../../../shared/widgets/pagination/pagination_controls.dart';
import '../../../shared/widgets/search/expense_search_filter_bar.dart';
import '../../review/services/review_service.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  @override
  void initState() {
    /// TODO: implement initState
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      initialLoading();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ReviewService().checkAndShowRating(context);
    });
  }

  FocusNode searchNode = FocusNode();
  final searchController = TextEditingController();

  /// How long typing has to pause before the search goes to the server.
  static const _searchPause = Duration(milliseconds: 600);
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  /// Searches for whatever the field holds *now*.
  ///
  /// The text is read here rather than captured when the key was pressed, so a
  /// search that fires after more typing asks for the latest text. A search
  /// already on its way is dropped by the provider in favour of this one, so
  /// typing while a result is loading is answered by the newest text only.
  Future<void> _runSearch() {
    _searchDebounce?.cancel();
    return context.read<ExpenseProvider>().gettingSearchedExpense(
      searchController.text.trim(),
      filter: context.read<CommonProvider>().domain,
      admin: context.read<UserProvider>().isAdmin,
      reset: true,
    );
  }

  /// A keystroke: wait for typing to settle before asking the server. An
  /// emptied field is not worth waiting on — the full list comes straight back.
  void _onSearchTyped(String text) {
    _searchDebounce?.cancel();
    if (text.trim().isEmpty) {
      _runSearch();
      return;
    }
    _searchDebounce = Timer(_searchPause, _runSearch);
  }

  @override
  Widget build(BuildContext context) {
    final expenseProvider = context.watch<ExpenseProvider>();
    final userProvider = context.read<UserProvider>();
    final commonProvider = context.watch<CommonProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
        // This screen sits inside HomeScreen, which already draws the title
        // bar. Its own app bar exists only to carry the search field below, so
        // the toolbar is collapsed — left at its default height it reserved a
        // full empty row and pushed the search field a toolbar's worth down
        // the page.
        toolbarHeight: 0,
        automaticallyImplyLeading: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          // Search row (48) + summary row (10 + 36 + 4).
          preferredSize: const Size.fromHeight(98),
          child: Consumer<ExpenseProvider>(
            builder: (context, value, child) {
              return ExpenseSearchFilterBar(
                title: 'expense',
                controller: searchController,
                // Both sit in the bar's summary row, on the same 20pt gutter
                // as the search field and the list below.
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Counted from what the user ticked, not from the domain's
                    // length: one filter can contribute several leaves, so the
                    // old count drifted as soon as a multi-leaf filter was on.
                    ActiveFiltersBadge(
                      count: commonProvider.activeFilterCount,
                      theme: Theme.of(context),
                      // With no filters ticked but a group-by chosen, the
                      // group-by pill is enough on its own — "No filters
                      // applied" next to it read as a contradiction.
                      hasGroupBy: expenseProvider.groupByField != null,
                    ),
                    if (expenseProvider.groupByField != null) ...[
                      if (commonProvider.activeFilterCount > 0)
                        const SizedBox(width: 6),
                      GroupByPill(
                        label: _groupByLabel(
                          expenseProvider.groupByField!,
                          expenseProvider.odooMajorVersion,
                        ),
                      ),
                    ],
                  ],
                ),
                trailing: PaginationControls(
                  totalRecords: expenseProvider.totalRecords,
                  pageSize: expenseProvider.pageSize,
                  canGoToPreviousPage: expenseProvider.canGoPrevious,
                  canGoToNextPage: expenseProvider.canGoNext,
                  onPreviousPage: () => expenseProvider.previousPage(
                    isAdmin: userProvider.isAdmin,
                    filter: commonProvider.domain,
                  ),
                  onNextPage: () => expenseProvider.nextPage(
                    admin: userProvider.isAdmin,
                    filter: commonProvider.domain,
                  ),
                  paginationText: expenseProvider.paginationText,
                  isDark: isDark,
                  theme: Theme.of(context),
                ),
                onChanged: _onSearchTyped,
                // The keyboard's search key means "done typing".
                onSubmitted: (_) => _runSearch(),
                onCleared: _runSearch,
                filterButtonKey: const Key('filter_button'),
                onFilterPressed: () =>
                    _openFilterSheet(context, expenseProvider, commonProvider),
              );
            },
          ),
        ),
      ),

      // The 20pt gutter lives inside each list (see [_listPadding]) rather than
      // around them: a list clips at its own edge, so with the gutter outside
      // the card shadows were cut off flat at the sides and top.
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              // Refresh re-runs what is on screen. It used to clear the
              // filters first, which made a pull-to-refresh silently widen
              // the list.
              onRefresh: _reloadList,
              child: expenseProvider.isGrouped
                  ? _buildGroupedBody(expenseProvider, commonProvider)
                  : expenseProvider.isLoading ||
                        !expenseProvider.hasLoadedExpenses
                  ? ExpenseCardSkeletonList(
                      padding: _listPadding,
                      shrinkWrap: false,
                    )
                  : expenseProvider.loadedExpense.isEmpty
                  ? MoboListEmptyState(
                      entityPlural: 'Expenses',
                      isFiltered:
                          commonProvider.domain.isNotEmpty ||
                          searchController.text.trim().isNotEmpty,
                      padding: _listPadding,
                      errorMessage: expenseProvider.listLoadError,
                      onClearFilters: () async {
                        _searchDebounce?.cancel();
                        commonProvider.clearSearchPanel();
                        expenseProvider.setGroupBy(null);
                        setState(() {
                          searchController.text = '';
                        });
                        await _reloadList();
                      },
                      onRetry: _reloadList,
                    )
                  : ListView.builder(
                      padding: _listPadding,
                      itemCount: expenseProvider.loadedExpense.length,
                      itemBuilder: (context, index) {
                        final singleItems =
                            expenseProvider.loadedExpense[index];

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
            ),
          ),
        ],
      ),
    );
  }

  /// Same 20pt gutter as the search bar above, with room at the top and bottom
  /// for the cards' shadows.
  // The bottom clears the floating add button: it reaches 72 above the bar.
  // Each card also carries a 10 bottom margin, so 72 + 10 leaves the last card
  // a 10 gap above the button.
  static const _listPadding = EdgeInsets.fromLTRB(20, 6, 20, 72);

  ///initial loading method
  Future initialLoading() async {
    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );
    final commonProvider = Provider.of<CommonProvider>(context, listen: false);
    final isAdmin = Provider.of<UserProvider>(context, listen: false).isAdmin;

    try {
      expenseProvider.changeLoading(true);
      await expenseProvider.getOdooVersion();

      // Odoo's Expenses action opens with `search_default_my_*expenses`, so
      // an administrator starts on their own expenses and widens the list by
      // removing the filter rather than by a separate toggle. A plain user's
      // list is already their own, so nothing is ticked for them.
      commonProvider.seedDefaultFilters(
        odooMajor: expenseProvider.odooMajorVersion,
        isAdmin: isAdmin,
      );

      if (expenseProvider.loadedExpense.isEmpty) {
        await commonProvider.applyFilters(
          context,
          odooMajor: expenseProvider.odooMajorVersion,
          isApprover: isAdmin,
          isAdmin: isAdmin,
          showAll: isAdmin,
        );
        await commonProvider.currentExpenseEmployee();
      }

      commonProvider.disposeInTax();
      await commonProvider.getFullTax();
    } catch (e) {
    } finally {
      expenseProvider.changeLoading(false);
    }
  }

  /// Reloads whatever the screen is currently showing — the flat list, the
  /// grouped sections or a search — with the filters that are in force.
  ///
  /// One path for refresh, retry and clear, because each of them used to
  /// rebuild the call itself and they had drifted apart: one cleared the
  /// filters, another dropped them, a third kept them.
  Future<void> _reloadList() async {
    final expenseProvider = context.read<ExpenseProvider>();
    final commonProvider = context.read<CommonProvider>();
    final isAdmin = context.read<UserProvider>().isAdmin;
    final search = searchController.text.trim();

    if (expenseProvider.isGrouped) {
      await expenseProvider.loadGroups(
        filter: commonProvider.domain,
        admin: isAdmin,
      );
      return;
    }

    if (search.isNotEmpty) {
      await expenseProvider.gettingSearchedExpense(
        search,
        filter: commonProvider.domain,
        admin: isAdmin,
        reset: true,
      );
      return;
    }

    await expenseProvider.loadExpenses(
      filter: commonProvider.domain,
      admin: isAdmin,
      reset: true,
    );
  }

  /// The label Odoo gives the grouped field, for the pill on the list header.
  String _groupByLabel(String field, int? odooMajor) {
    final match = ExpenseSearchCatalog.groupBys(
      odooMajor: odooMajor,
    ).where((option) => option.field == field);
    return match.isEmpty ? field : match.first.label;
  }

  /// The list under an active Group By: section headers from `read_group`,
  /// each opening to its own records.
  Widget _buildGroupedBody(
    ExpenseProvider expenseProvider,
    CommonProvider commonProvider,
  ) {
    if (expenseProvider.isLoadingGroups) {
      return ListView.builder(
        padding: _listPadding,
        itemCount: 5,
        itemBuilder: (context, index) => const ExpenseGroupHeaderSkeleton(),
      );
    }

    if (expenseProvider.groups.isEmpty) {
      // Grouped, so a filter or grouping is always in force here.
      return MoboListEmptyState(
        entityPlural: 'Expenses',
        isFiltered: true,
        padding: _listPadding,
        onClearFilters: () async {
          _searchDebounce?.cancel();
          commonProvider.clearSearchPanel();
          expenseProvider.setGroupBy(null);
          setState(() {
            searchController.text = '';
          });
          await _reloadList();
        },
      );
    }

    return ExpenseGroupList(groups: expenseProvider.groups);
  }

  /// True from the tap that opens the filter panel until the panel is gone.
  ///
  /// Opening it is not instant: with no filter state yet it first waits on a
  /// server call for the current employee, and only then shows the sheet. The
  /// button stays tappable for that whole wait — seconds on a slow device or
  /// connection — and every tap began another open that showed its own sheet
  /// when its call came back, leaving several stacked on top of each other.
  bool _isFilterSheetOpen = false;

  /// Opens the filter panel for the expenses list.
  Future<void> _openFilterSheet(
    BuildContext context,
    ExpenseProvider expenseProvider,
    CommonProvider commonProvider,
  ) async {
    if (_isFilterSheetOpen) return;
    _isFilterSheetOpen = true;
    try {
      await _showFilterSheet(context, expenseProvider, commonProvider);
    } finally {
      _isFilterSheetOpen = false;
    }
  }

  Future<void> _showFilterSheet(
    BuildContext context,
    ExpenseProvider expenseProvider,
    CommonProvider commonProvider,
  ) async {
    final userProvider = context.read<UserProvider>();
    final isAdmin = userProvider.isAdmin;
    // Team Approver is what Odoo gates "My Team" behind; this app's admin role
    // implies it, and a plain user does not have it.
    final isApprover = isAdmin;
    // Read from the provider rather than the session: the sheet has to open
    // whether or not a session lookup succeeds, and the uid the domain needs
    // is resolved at apply time, where the RPCs happen anyway.
    final odooMajor = expenseProvider.odooMajorVersion;

    commonProvider.changing(true);
    // Not awaited: the sheet does not use the employee, and waiting on the
    // server for it (with its full-size avatar) held the sheet back for as
    // long as the round trip took. It still lands in the provider for the
    // add/edit forms that read it.
    if (commonProvider.domain.isEmpty) {
      commonProvider.currentExpenseEmployee().catchError((_) {});
    }

    if (!mounted) return;

    // Awaited, so the guard above stays closed until the sheet is dismissed —
    // including while it is open, when the button is covered anyway.
    await showModalBottomSheet(
      // Transparent: the sheet draws its own top-rounded surface.
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      isDismissible: true,
      constraints: BoxConstraints(
        minWidth: MediaQuery.of(context).size.width,
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      context: context,
      builder: (BuildContext sheetContext) {
        return ExpenseFilterSheet(
          isAdmin: isAdmin,
          isApprover: isApprover,
          odooMajor: odooMajor,
          groupByField: expenseProvider.groupByField,
          onClearAll: () async {
            _searchDebounce?.cancel();
            commonProvider.clearSearchPanel();
            commonProvider.currentExpenseEmployee();
            expenseProvider.setGroupBy(null);
            expenseProvider.changeFkTogle(0);

            Navigator.pop(sheetContext, false);

            setState(() => searchController.text = '');
            await expenseProvider.loadExpenses(reset: true);
          },
          onApply: (groupBy) async {
            _searchDebounce?.cancel();
            setState(() {
              searchController.text = '';
            });
            expenseProvider.setGroupBy(groupBy);
            expenseProvider.changeFkTogle(0);
            Navigator.pop(sheetContext);

            await commonProvider.applyFilters(
              context,
              odooMajor: odooMajor,
              isApprover: isApprover,
              isAdmin: isAdmin,
              // An administrator queries unscoped and narrows with Odoo's own
              // "My Expenses" filter, the way the web client does; a plain
              // user's query is scoped to them whatever they pick.
              showAll: isAdmin,
            );
          },
        );
      },
    );
  }
}
