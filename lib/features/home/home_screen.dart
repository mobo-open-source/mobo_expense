import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/features/home/report/report_screen.dart';
import 'package:mobo_expenses/provider/bottom_nav_provider.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:provider/provider.dart';
import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';

import '../../core/constants/constants.dart';
import '../../core/routing/page_transition.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/database_expiry_guard.dart';
import '../../core/services/odoo_session_manager.dart';
import '../../core/widgets/floating_add_expense.dart';
import '../../core/widgets/floating_button_widget.dart';
import '../../provider/user_provider.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../company/providers/company_provider.dart';
import '../company/widgets/company_selector_widget.dart';
import '../profile/pages/profile_screen.dart';
import '../profile/providers/profile_provider.dart';
import 'approval_screen.dart';
import 'category/categories_screen.dart';
import 'dashboard_screen.dart';
import 'expense/expenses_screen.dart';
import 'widget/home_bottom_bar.dart';
import '../../shared/widgets/dialogs/app_update_alert.dart';

class HomeScreen extends StatefulWidget {
  final bool isTest;

  const HomeScreen({super.key, this.isTest = false});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  /// Tabs the user has actually switched to at least once.
  ///
  /// Paired with the `IndexedStack` below: a tab only starts building (and
  /// firing its own `initState` fetch) the first time it is visited, then
  /// stays mounted for the rest of the session. Building every tab up front
  /// — the simplest fix for state loss on tab switch — would fire all five
  /// admin tabs' initial network calls simultaneously the moment Home
  /// appears, not just the one actually on screen.
  final Set<int> _visitedTabIndices = {0};

  @override
  void initState() {
    super.initState();

    if (widget.isTest == false) {
      // Without this, `didChangeAppLifecycleState` below is never called.
      WidgetsBinding.instance.addObserver(this);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<CompanyProvider>().initialize();
          context.read<ProfileProvider>().fetchUserProfile();
        }
      });

      OdooSessionManager.getCurrentSession().then((session) {
        ConnectivityService.instance.setCurrentServerUrl(session?.serverUrl);
        if (mounted) {
          setState(() {
            _isLoadingSession = false;
          });
        }
      });
    }
  }

  bool _isLoadingSession = true;

  Future<void> _validateSession() async {
    try {
      final isValid = await OdooSessionManager.isSessionValid();
      if (!isValid && mounted) {
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil('/server_setup', (route) => false);
      } else if (mounted) {
        final session = await OdooSessionManager.getCurrentSession();
      }
    } catch (e) {}
  }

  static final List<Widget> _screens = <Widget>[
    DashboardScreen(),
    ExpensesScreen(),
    ApprovalScreen(),
    CategoriesScreen(),
    ReportScreen(),
  ];

  static final List<Widget> _screensUser = <Widget>[
    DashboardScreen(),
    ExpensesScreen(),
    ReportScreen(),
  ];

  final List<String> _title = [
    'Dashboard',
    'Expense',
    'Approval',
    'Category',
    'Report',
  ];
  final List<String> _titleUser = ['Dashboard', 'Expense', 'Report'];

  @override
  void dispose() {
    if (!widget.isTest) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.isTest) return;

    if (state == AppLifecycleState.resumed) {
      _validateSession();

      // The session may have been ended in Odoo while the app was away
      // (Preferences → Devices → Log out); land on login now rather than at
      // the next refresh.
      unawaited(OdooSessionManager.verifySession());

      // Not awaited: it makes a server round trip, and resume must not wait on
      // it. It guards itself against overlapping and repeated resumes.
      unawaited(DatabaseExpiryGuard.enforce());

      if (mounted) {
        context.read<ProfileProvider>().fetchUserProfile();
      }
    }

    super.didChangeAppLifecycleState(state);
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final bottom = context.watch<BottomNavProvider>();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final page = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,

        title: userProvider.isAdmin
            ? Text(
                _title[bottom.index.clamp(0, _title.length - 1)],
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              )
            : Text(
                _titleUser[bottom.index.clamp(0, _titleUser.length - 1)],
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),

        actions: _buildProfileActions(context),
        actionsPadding: EdgeInsets.symmetric(horizontal: 5),
      ),
      body: Consumer<BottomNavProvider>(
        builder: (context, bottomNavProvider, child) {
          // A user has three tabs where an administrator has five, so the
          // index is clamped to the set actually being shown: a role that
          // resolves to "user" while a later tab is selected — an account
          // switch, or rights withdrawn on the server — must fall back to a
          // real tab rather than read past the end of the list.
          final screens = userProvider.isAdmin ? _screens : _screensUser;
          final index = bottomNavProvider.index.clamp(0, screens.length - 1);
          _visitedTabIndices.add(index);

          // An IndexedStack, not a plain `screens[index]` swap: the previous
          // version only ever mounted one tab's Element at a time, so
          // switching away and back replaced it with a brand new one —
          // `initState` ran again and each screen's `isInitialLoading`/
          // `isLoading` flag reset to true, showing its shimmer skeleton on
          // every single revisit rather than only the first one. Every
          // visited tab now stays mounted (state, scroll position and
          // already-loaded data intact) beneath whichever one is on screen;
          // an unvisited one is a cheap placeholder until the user actually
          // taps it, so tabs the user never opens never fetch their data.
          return IndexedStack(
            index: index,
            children: [
              for (var i = 0; i < screens.length; i++)
                _visitedTabIndices.contains(i)
                    ? screens[i]
                    : const SizedBox.shrink(),
            ],
          );
        },
      ),

      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: widget.isTest
          ? const SizedBox.shrink()
          : gettingFloatingAction(bottom.index, isAdmin: userProvider.isAdmin),

      bottomNavigationBar: Consumer<BottomNavProvider>(
        builder: (context, bottomProvider, child) => HomeBottomBar(
          isAdmin: userProvider.isAdmin,
          currentIndex: bottomProvider.index,
          onTap: bottomProvider.changeIndex,
        ),
      ),
    );

    // The store check starts timers and network calls a widget test cannot let
    // run, so the update prompt is left out under `isTest`.
    return widget.isTest ? page : AppUpdateAlert(child: page);
  }

  List<Widget> _buildProfileActions(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return [
      /// Company selector
      CompanySelectorWidget(
        onCompanyChanged: () async {
          if (!mounted) return;
          final userProvider = context.read<UserProvider>();
          final expense = context.read<ExpenseProvider>();
          final commonProvider = context.read<CommonProvider>();
          final bottom = context.read<BottomNavProvider>();

          try {
            expense.reset();
            commonProvider.reset();
            expense.changeLoading(true);

            expense.initialExpense();
            await expense.expenseInitial();

            await expense.getOdooVersion();
            expense.changeFkTogle(0);

            await expense.getExpenses(context, userProvider.isAdmin);
            expense.initialExpense();

            await expense.loadExpenses(
              reset: true,
              admin: userProvider.isAdmin,
            );

            await expense.loadExpensesApproval(
              isApproved: true,
              admin: true,
              reset: true,
            );

            await commonProvider.getFullTax();

            await expense.gettingPurchaseJournal();
            await commonProvider.getAllCategory(reset: true);

            await commonProvider.getMonthlyBasisReport();
            await commonProvider.getPaidExpenseReport();
            await commonProvider.getCategoryReport();
            final session = await OdooSessionManager.getCurrentSession();

            // Compared on the major alone: an exact `== '19'` match only ever
            // held for a session saved by a password login, and silently
            // stopped holding once the session was refreshed and the version
            // came back as "19.0".
            final isOdoo19OrLater = session?.isOdooAtLeast(19) ?? false;
            if (userProvider.isAdmin) {
              await commonProvider.getCompanyMonthlyExpense();
              await commonProvider.getCompanyWiseCategories();
              if (isOdoo19OrLater)
                await commonProvider.getCompanyWiseDepartment();
              await commonProvider.getCompanyEmployees();
            }

            /// Get the newly selected company name for better feedback
            final provider = context.read<CompanyProvider>();
            final companyName =
                provider.selectedCompany?['name']?.toString() ?? 'company';

            /// Refresh profile data
            await context.read<ProfileProvider>().fetchUserProfile();

            /// Show success message
            CustomSnackbar.showSuccess(context, 'Switched to $companyName');
          } catch (e) {
          } finally {
            expense.changeLoading(false);
            // `reset()` above puts the provider back into its first-load
            // state, and the dashboard's own initial load runs once from
            // initState — it cannot run again while the screen stays mounted.
            // Without clearing the flag here the dashboard skeleton never went
            // away after a company change.
            expense.setInitialLoading(false);
            expense.markInitialLoaded();
          }
        },
      ),
      Consumer<ProfileProvider>(
        builder: (context, profileProvider, child) {
          final userAvatar = profileProvider.userAvatar;
          final isLoading = profileProvider.isLoading && userAvatar == null;

          return IconButton(
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: isLoading
                  ? const SizedBox(
                      key: ValueKey('avatar_loading'),
                      width: 30,
                      height: 30,
                      child: ShimmerCircle(size: 30),
                    )
                  : (userAvatar != null
                        ? ClipOval(
                            child: Image.memory(
                              profileProvider.userAvatar!,
                              height: 30,
                              width: 30,
                              fit: BoxFit.fill,
                              errorBuilder: (context, error, stackTrace) {
                                return CircleAvatar(
                                  radius: 15,
                                  backgroundColor: isDark
                                      ? Colors.grey[700]
                                      : Colors.grey[300],
                                  child: HugeIcon(
                                    icon: HugeIcons.strokeRoundedUserCircle,
                                    size: 30,
                                    color: isDark
                                        ? Colors.grey[500]
                                        : Colors.grey[600],
                                  ),
                                );
                              },
                            ),
                          )
                        : CircleAvatar(
                            key: const ValueKey('avatar_placeholder'),
                            radius: 16,
                            backgroundColor: isDark
                                ? Colors.grey[800]
                                : Colors.grey[300],
                            child: HugeIcon(
                              icon: HugeIcons.strokeRoundedUserCircle,
                              color: isDark ? Colors.white70 : Colors.black54,
                              size: 18,
                            ),
                          )),
            ),
            onPressed: () {
              Navigator.push(
                context,
                dynamicRoute(context, const ProfileScreen()),
              ).then((_) {
                /// Refresh profile data after returning from profile screen
                if (mounted) {
                  context.read<ProfileProvider>().fetchUserProfile();
                }
              });
            },
          );
        },
      ),
    ];
  }

  Widget gettingFloatingAction(int index, {bool isAdmin = false}) {
    switch (index) {
      case 0:
        return floatingActionButtonWidget(context, isAdmin: isAdmin);
      case 1:
        return floatingActionButtonAddingExpense(context);

      default:
        return SizedBox();
    }
  }
}
