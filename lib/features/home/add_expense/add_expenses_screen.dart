import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:mobo_expenses/features/home/add_expense/widget/adding_form.dart';
import 'package:mobo_expenses/features/company/providers/company_provider.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/provider/user_provider.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/constants.dart';
import '../../../core/utils/show_back_dialog.dart';
import '../../../core/utils/amount.dart';
import '../../../core/widgets/custom_card_h.dart';
import '../../../shared/widgets/forms/mobo_field_shell.dart';
import '../../../core/widgets/employee_avatar.dart';
import '../../../core/widgets/submit_button.dart';
import '../../../core/widgets/receipt_card.dart';
import '../../../core/widgets/textform_search_listing.dart';
import '../../../provider/bottom_nav_provider.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../review/services/review_service.dart';
import '../home_screen.dart';
import '../expense/helper/expense_refresh.dart';
import '../../../shared/widgets/forms/mobo_select_field.dart';

class AddExpensesScreen extends StatefulWidget {
  const AddExpensesScreen({super.key});

  @override
  State<AddExpensesScreen> createState() => _AddExpensesScreenState();
}

class _AddExpensesScreenState extends State<AddExpensesScreen> {
  @override
  void initState() {
    super.initState();

    // Before the first build, so a receipt picked on a form that was then
    // abandoned is not shown, or sent, here.
    context.read<ExpenseProvider>().resetAttachmentState();

    Future.microtask(() async {
      try {
        final commonProvider = Provider.of<CommonProvider>(
          context,
          listen: false,
        );

        // A user with no `hr.employee` record in this company makes this
        // throw; that must not stop an admin's employee list from loading.
        try {
          await commonProvider.currentExpenseEmployee();
        } catch (_) {}
        if (!mounted) return;

        // An admin may file the expense as someone else, so the field stays
        // open for them (see `enabled` below). `employeeList` starts empty and
        // is otherwise only filled by typing a search, so without this the
        // dropdown would show nothing but the auto-selected employee — or
        // nothing at all for an admin with no `hr.employee` record of their own.
        // Loading the company's employees up front gives them a list to pick
        // from as soon as the field opens. A plain user is locked to
        // themselves, so there is nothing to load for them.
        final userProvider = Provider.of<UserProvider>(context, listen: false);
        if (userProvider.isAdmin) {
          await commonProvider.gettingTypedList('');
        }
      } finally {
        if (mounted) setState(() => _employeeLoading = false);
        _loadFinished();
      }
    });

    setState(() {
      titleController.addListener(() => setState(() {}));
      amountController.addListener(() => setState(() {}));
      // Without this, a note typed on its own would not rebuild the screen, and
      // the back gate below would not know the form had been touched.
      note.addListener(() => setState(() {}));
      dateController.text = DateFormat('dd-MM-yyyy').format(DateTime.now());
      _openedOn = dateController.text;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) => initialCalling());
  }

  /// What the form held once it had finished loading, for telling what the user
  /// changed from what the screen put there itself.
  ///
  /// Category, taxes and who paid live on the shared [CommonProvider], so they
  /// can be left over from the last form, and the employee is filled in by a
  /// server call after the screen is up. Neither is the user's doing, so they
  /// are only compared with the values they had when the loading was over.
  String _openedOn = '';
  int? _baseEmployee;
  int? _baseCategory;
  String _basePaidBy = '';
  List<int> _baseTaxes = const [];

  /// False until the employee and the taxes have both loaded; until then the
  /// provider-held parts are not compared at all.
  bool _loaded = false;
  int _loadsPending = 2;

  /// Whether the employee field is still waiting for its first load.
  ///
  /// Kept on the screen rather than read from [CommonProvider.isLoading]: that
  /// flag is shared by every fetch the provider makes — the employee, the
  /// taxes, the admin's employee list, and each keystroke of the field's own
  /// search — and each one flips it on and off on its own. The field swapped
  /// between skeleton and form every time one of them started or ended, which
  /// is the blinking. This one goes from true to false exactly once.
  bool _employeeLoading = true;

  /// Whether the admin's employee list was already retried after load.
  bool _adminListRequested = false;

  void _loadFinished() {
    if (!mounted || --_loadsPending > 0) return;

    final common = context.read<CommonProvider>();
    _baseEmployee = common.selctedEmployee?.id;
    _baseCategory = common.selectedCategory?.id;
    _basePaidBy = common.paidBy.text.trim();
    _baseTaxes = _taxIds(common);
    setState(() => _loaded = true);
  }

  static List<int> _taxIds(CommonProvider common) =>
      (common.selectedTax.map((tax) => tax.id).toList()..sort());

  /// Whether leaving now would throw away something the user did: text typed,
  /// a receipt picked, or a choice made that differs from what the form
  /// opened with.
  bool _hasUnsavedInput(CommonProvider common, ExpenseProvider expense) {
    if (titleController.text.trim().isNotEmpty ||
        amountController.text.trim().isNotEmpty ||
        note.text.trim().isNotEmpty ||
        dateController.text.trim() != _openedOn ||
        expense.attachment != null) {
      return true;
    }
    if (!_loaded) return false;

    return common.selctedEmployee?.id != _baseEmployee ||
        common.selectedCategory?.id != _baseCategory ||
        common.paidBy.text.trim() != _basePaidBy ||
        !listEquals(_taxIds(common), _baseTaxes);
  }

  /// Asks before leaving a form that has been filled in. True to leave.
  Future<bool> _confirmDiscard() {
    return showBackDialog(
      context,
      title: 'Discard changes?',
      subtitle:
          "You have unsaved changes that will be lost if you leave this page. "
          "Are you sure you want to discard them?",
      leftButtonName: "Stay",
      rightButtonName: "Leave",
      function: () {
        Navigator.pop(context, true);
      },
    );
  }

  bool isEmployee = false;
  bool isDescription = false;
  bool isCategory = false;

  final titleController = TextEditingController();
  final amountController = TextEditingController();
  final dateController = TextEditingController();
  final note = TextEditingController();

  final formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    titleController.dispose();
    amountController.dispose();
    dateController.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.read<UserProvider>();
    final companyName =
        context.read<CompanyProvider>().selectedCompany?['name'] as String?;
    final expenseProvider = context.watch<ExpenseProvider>();
    // Watched here as well as in the form's own Consumer, because the gate
    // below is decided at build time and a choice made in the form (a category,
    // a tax) changes only the provider.
    final common = context.watch<CommonProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      canPop: _submitting || !_hasUnsavedInput(common, expenseProvider),
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _submitting) return;

        final leave = await _confirmDiscard();
        if (leave && context.mounted) Navigator.of(context).pop(result);
      },
      child: Scaffold(
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
        appBar: AppBar(
          backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
          elevation: 0,

          /// title
          title: Text(
            "Create Expense",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),

          /// leading
          leading: GestureDetector(
            // Through the same gate as the system back button: straight out for
            // an untouched form, a prompt for a filled-in one.
            onTap: () => Navigator.maybePop(context),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedArrowLeft01,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: SingleChildScrollView(
            child: Consumer<CommonProvider>(
              builder: (context, commonProvider, child) {
                // The admin role can resolve after initState ran, in which case
                // the up-front load was skipped; load the list once it does.
                if (userProvider.isAdmin &&
                    !_employeeLoading &&
                    !_adminListRequested &&
                    commonProvider.employeeList.isEmpty) {
                  _adminListRequested = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) commonProvider.gettingTypedList('');
                  });
                }
                return Column(
                  children: [
                    customCardWithHeading(
                      "Employee Details",
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Whoever is creating this expense is the default
                          // employee on it — set once, in `initState`, from the
                          // logged-in user's own `hr.employee` record. An admin
                          // may still file an expense on someone else's behalf,
                          // so the field stays open for them; a plain user
                          // cannot file one as anyone but themselves, so it is
                          // locked to whatever was auto-selected. A plain user
                          // with no `hr.employee` record at all has nothing to
                          // lock to, so the field reads as disabled with a hint
                          // explaining why rather than an empty "Search
                          // employees" that invites a tap that can't do
                          // anything.
                          // A skeleton only until the employee (and, for an admin, the
                          // employee list) first arrives — never again, so a
                          // search or an unrelated fetch cannot swap the field
                          // out from under the user.
                          _employeeLoading
                              ? const AppShimmer(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ShimmerLine(width: 70, height: 12),
                                      SizedBox(height: 10),
                                      ShimmerBox(
                                        height: 48,
                                        borderRadius: BorderRadius.all(
                                          Radius.circular(12),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : MoboSingleSelectField<int>(
                                  label: 'Employee',
                                  isRequired: true,
                                  hintText: 'Search employees',
                                  panelTitle: 'Select Employee',
                                  searchable: true,
                                  allowClear: false,
                                  enabled: userProvider.isAdmin,
                                  errorText:
                                      !userProvider.isAdmin &&
                                          commonProvider.selctedEmployee == null
                                      ? 'Current user is not an employee of ${companyName ?? 'this company'}'
                                      : isEmployee
                                      ? 'Employee is required'
                                      : null,
                                  onSearchChanged: (value) =>
                                      commonProvider.gettingTypedList(value),
                                  options: _employeeOptions(commonProvider),
                                  selected: commonProvider.selctedEmployee?.id,
                                  onChanged: (id) {
                                    if (id == null) return;
                                    final match = commonProvider.employeeList
                                        .where((employee) => employee.id == id);
                                    if (match.isEmpty) return;
                                    setState(() {
                                      isEmployee = false;
                                      commonProvider.addEmployee(match.first);
                                    });
                                  },
                                ),
                        ],
                      ),
                    ),

                    SizedBox(height: 16),

                    Form(
                      key: formKey,
                      child: AddingForm(
                        selectedExpenseCategory:
                            commonProvider.selectedCategory,
                        selectedTax: commonProvider.selectedTax,

                        taxAmount: commonProvider.taxAmount,
                        catogoryList: commonProvider.categoryList,
                        taxes: commonProvider.totalTax,
                        title: titleController,
                        date: dateController,
                        amount: amountController,
                        gettingTax: (value) {
                          commonProvider.gettingTaxAmount(
                            commonProvider.selectedTax,
                            value,
                          );
                        },
                        taxSelection: (value) {
                          commonProvider.selectTax(value);
                        },
                        categorySelection: (value) {
                          commonProvider.getSelectedCategory(value);
                        },
                      ),
                    ),
                    SizedBox(height: 16),
                    customCardWithHeading(
                      "Payed By",
                      bodyPadding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                      Column(
                        children: [
                          RadioMenuButton(
                            value: "company_account",
                            groupValue: commonProvider.paidBy.text,
                            onChanged: (value) {
                              commonProvider.changePaidBy(value!);
                            },
                            child: Text(
                              "Company",
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                          RadioMenuButton(
                            value: "own_account",
                            groupValue: commonProvider.paidBy.text,
                            onChanged: (value) {
                              commonProvider.changePaidBy(value!);
                            },
                            child: Text("Self", style: TextStyle(fontSize: 13)),
                          ),
                        ],
                      ),
                    ),

                    SizedBox(height: 16),

                    customCardWithHeading(
                      'Additional Information',
                      bodyPadding: const EdgeInsets.fromLTRB(16, 10, 16, 20),

                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Add reciept",
                            style: GoogleFonts.manrope(
                              fontSize: 13,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          SizedBox(height: 10),

                          expenseProvider.attachment == null
                              ? Column(
                                  children: [
                                    GestureDetector(
                                      onTap: () async {
                                        try {
                                          await expenseProvider
                                              .selectFileFromDevice();
                                        } catch (e) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                "Failed to pick file: ${e.toString()}",
                                              ),
                                              behavior:
                                                  SnackBarBehavior.floating,
                                            ),
                                          );
                                        }
                                      },
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minHeight: 50,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 10,
                                        ),
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          color: isDark
                                              ? const Color(0xFF2C2C2C)
                                              : moboInputFill,
                                        ),
                                        child: Row(
                                          children: [
                                            HugeIcon(
                                              icon: HugeIcons
                                                  .strokeRoundedAttachment02,
                                              color: isDark
                                                  ? Colors.white
                                                  : Colors.black,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                "please add your expense receipt",
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelMedium
                                                    ?.copyWith(
                                                      color: isDark
                                                          ? Colors.white
                                                          : Colors.black,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : ReceiptCard(
                                  attachment: expenseProvider.attachment!,
                                  onRemove: expenseProvider.deleteAttachment,
                                ),
                          SizedBox(height: 10),

                          Text(
                            "Notes (Optional)",
                            style: GoogleFonts.manrope(
                              fontSize: 13,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          SizedBox(height: 10),

                          textFormSearchListingWidget(
                            isDark: isDark,
                            error: false,
                            controller: note,
                            readOnly: false,
                            isLeading: false,
                            isSearching: true,
                            hintText: "Add your comments..",
                            isItNotes: true,
                          ),
                        ],
                      ),
                    ),
                    // Spacing at the end of the scroll, not a permanent grey
                    // strip above the footer.
                    const SizedBox(height: 20),
                  ],
                );
              },
            ),
          ),
        ),

        // Pinned under the form rather than scrolled with it, so Create is
        // always on screen however long the form is.
        // The Events create-form footer surface, flat: no shadow band above
        // the button.
        bottomNavigationBar: Container(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Consumer<CommonProvider>(
                builder: (context, commonProvider, child) {
                  final isActive = commonProvider.isFormReady(
                    title: titleController.text,
                    amount: amountController.text,
                    date: dateController.text,
                  );

                  return submitButton(
                    onclick: isActive ? () => _submit(commonProvider) : null,
                    title: "Create Expense",
                    isLoading: _submitting,
                    loadingLabel: 'Adding Expense...',
                    color: MoboColor.redColor,
                    leading: const HugeIcon(
                      icon: HugeIcons.strokeRoundedFileAdd,
                      color: Colors.white,
                      size: 20,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// True from the moment Create is accepted until the attempt is over.
  ///
  /// Set before anything is awaited, so a second tap that lands before the
  /// loading dialog's route is up cannot start a second attempt — and two
  /// attempts create two expenses.
  bool _submitting = false;

  Future<void> _submit(CommonProvider commonProvider) async {
    if (_submitting) return;
    setState(() => _submitting = true);

    try {
      final employee = commonProvider.selctedEmployee;
      final category = commonProvider.selectedCategory;
      final amount = parseAmount(amountController.text);

      final formValid = formKey.currentState?.validate() ?? false;
      if (employee == null) setState(() => isEmployee = true);

      // The values read below are the ones just checked — `selectedCategory!`
      // and `double.parse` used to be trusted to have been validated
      // elsewhere.
      if (!formValid ||
          employee == null ||
          category == null ||
          amount == null ||
          amount <= 0) {
        CustomSnackbar.showWarning(context, "Please check the required field");
        return;
      }

      final expenseProvider = context.read<ExpenseProvider>();

      // The button shows the loading state for the whole attempt, the refresh
      // included, and it clears in `finally` however the attempt ends.
      final ok = await expenseProvider.submitExpense(
        paymentBy: commonProvider.paidBy.text,
        employeeId: employee.id,
        name: titleController.text.trim(),
        amount: amount,
        taxId: commonProvider.selectedTax.map((e) => e.id).toList(),
        date: dateController.text,
        categoryId: category.id,
        notes: note.text.trim(),
        attachment: expenseProvider.attachment,
        employeeCompanyId:
            employee.companyId != null && employee.companyId!.isNotEmpty
            ? employee.companyId![0] as int?
            : null,
      );

      // The expense is already saved at this point, so a refresh that
      // fails must not turn the result into a failure.
      if (ok && mounted) await _refreshQuietly();
      final created = ok;

      if (!mounted) return;

      if (!created) {
        CustomSnackbar.showError(
          context,
          "Could not add the expense. Please try again.",
        );
        return;
      }

      context.read<BottomNavProvider>().changeIndex(1);

      if (expenseProvider.lastSubmitAttachmentFailed) {
        CustomSnackbar.showWarning(
          context,
          "Expense added, but the receipt could not be attached. "
          "Open it and attach the receipt again.",
        );
      } else {
        CustomSnackbar.showSuccess(context, "Successfully added Expense");
      }

      ReviewService().trackSignificantEvent();

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => HomeScreen()),
        (Route<dynamic> route) => false,
      );
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(
          context,
          "Could not add the expense. Please try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// The list, the dashboard totals and the reports all move when an expense
  /// is created; this refreshes every one of them.
  Future<void> _refreshQuietly() async {
    try {
      await refreshAfterExpenseChange(context);
    } catch (_) {}
  }

  ///initial loading
  initialCalling() async {
    try {
      final userProver = Provider.of<UserProvider>(context, listen: false);

      final expenseProvider = Provider.of<ExpenseProvider>(
        context,
        listen: false,
      );
      expenseProvider.expenseInitial();

      final commonProvider = Provider.of<CommonProvider>(
        context,
        listen: false,
      );

      commonProvider.disposeInTax();

      await commonProvider.getFullTax();
    } catch (e) {
    } finally {
      _loadFinished();
    }
  }

  /// The employee dropdown's options, with an avatar leading each name.
  ///
  /// [CommonProvider.employeeList] holds the company's employees (loaded on
  /// open for an admin) or whoever they have since searched for. The selected
  /// employee is always listed first, followed by the rest of the list; it is
  /// added in when the list doesn't (yet) include it, and not repeated when
  /// it does.
  List<MoboSelectOption<int>> _employeeOptions(CommonProvider commonProvider) {
    final chosen = commonProvider.selctedEmployee;

    final options = commonProvider.employeeList
        .where((employee) => employee.id != chosen?.id)
        .map(
          (employee) => MoboSelectOption<int>(
            value: employee.id,
            label: employee.name,
            leading: EmployeeAvatar(employee: employee),
          ),
        )
        .toList();

    if (chosen != null) {
      options.insert(
        0,
        MoboSelectOption<int>(
          value: chosen.id,
          label: chosen.name,
          leading: EmployeeAvatar(employee: chosen),
        ),
      );
    }
    return options;
  }
}
