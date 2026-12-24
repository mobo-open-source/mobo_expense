import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../shared/widgets/forms/mobo_select_field.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/provider/user_provider.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/constants.dart';
import '../../../core/utils/show_back_dialog.dart';
import '../../../core/widgets/custom_card_h.dart';
import '../../../core/widgets/employee_avatar.dart';
import '../../../core/widgets/submit_button.dart';
import '../../../core/widgets/receipt_card.dart';
import '../../../core/widgets/textform_search_listing.dart';
import '../../../provider/common_provider.dart';
import '../../../provider/expense_provider.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../home_screen.dart';
import '../../../shared/widgets/forms/mobo_field_shell.dart';
import '../expense/helper/expense_refresh.dart';
import 'expense_form_snapshot.dart';

class EditExpense extends StatefulWidget {
  final Expense currentExpense;

  const EditExpense({super.key, required this.currentExpense});

  @override
  State<EditExpense> createState() => _EditExpenseState();
}

class _EditExpenseState extends State<EditExpense> {
  /// How the form looked when it opened. "Edited" means "differs from this".
  ///
  /// The receipt and tax parts are only known once loading finishes, so until
  /// then [_ready] is false and nothing can be saved.
  late ExpenseFormSnapshot _baseline;
  bool _ready = false;

  /// True from the moment Update is accepted until the attempt is over, so a
  /// second tap cannot start a second write.
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    // Before the first build: the receipt state lives on a shared provider, so
    // a file picked on a form that was abandoned would otherwise be shown here
    // and sent with this expense.
    context.read<ExpenseProvider>().resetAttachmentState();

    // Taken now, from what `initial()` put in the controllers, so anything the
    // user types while the rest is still loading counts as an edit.
    _baseline = _snapshot(
      context.read<CommonProvider>(),
      context.read<ExpenseProvider>(),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      initialCalling();
    });
  }

  ExpenseFormSnapshot _snapshot(
    CommonProvider common,
    ExpenseProvider expense,
  ) {
    return ExpenseFormSnapshot.of(
      employeeId: common.selctedEmployee?.id,
      description: common.discriptionController.text,
      date: common.dateController.text,
      categoryId: common.selectedCategory?.id,
      paidBy: common.paidBy.text,
      amountText: common.priceController.text,
      taxIds: common.selectedTax.map((tax) => tax.id),
      note: common.note.text,
      attachment: expense.attachment,
    );
  }

  @override
  Widget build(BuildContext context) {
    final expenseProvider = context.watch<ExpenseProvider>();
    final userProvider = context.watch<UserProvider>();
    final common = context.watch<CommonProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Read on every build, so the button and the leave prompt follow the form
    // exactly: Update is live only for a form that has been edited and is
    // complete, and leaving asks only when there is something to lose.
    final snapshot = _snapshot(common, expenseProvider);
    final isEdited = _ready && snapshot != _baseline;
    final canSave = isEdited && snapshot.isComplete && !_saving;

    // Required-field messages follow the form too, rather than waiting for a
    // failed tap: the button is disabled while one is showing, so a message
    // that only appeared on tap could never appear.
    final employeeError = _ready && !snapshot.hasEmployee;
    final descriptionError = _ready && !snapshot.hasDescription;
    final categoryError = _ready && !snapshot.hasCategory;
    final amountError = _ready && !snapshot.hasValidAmount;

    return PopScope(
      canPop: !isEdited || _saving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _saving) return;

        final leave = await _confirmDiscard();
        if (leave && context.mounted) Navigator.of(context).pop(result);
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
          title: Text(
            "Edit Expense",
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontWeight: FontWeight.w600,
            ),
          ),
          leading: GestureDetector(
            // Goes through the same gate as the system back button: straight
            // out when nothing was edited, a prompt when something was.
            onTap: () => Navigator.maybePop(context),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedArrowLeft01,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
          ),
          actionsPadding: EdgeInsets.only(right: 20),
        ),
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,

        body: Consumer<CommonProvider>(
          builder: (context, commonProvider, child) {
            return SingleChildScrollView(
              child: Padding(
                padding: MoboPadding.pagePadding,
                // The skeleton is for this form's own load, which `_ready`
                // marks: false until [initialCalling] is over, true for good
                // after. `isLoading` is not that — it is the list's flag too,
                // and any fetch that touches it (the receipt, the list and
                // totals a save reloads behind the loading dialog) flipped the
                // form to skeletons and back, losing its scroll position each
                // time.
                child: !_ready
                    ? const _EditExpenseSkeleton()
                    : Column(
                        children: [
                          customCardWithHeading(
                            'Employee Details',
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 10),

                                // The same rule as creating an expense: an
                                // admin may file this on someone else's
                                // behalf, so their field stays open; a plain
                                // user cannot change whose expense this is,
                                // so it is locked to whoever it already
                                // belongs to.
                                MoboSingleSelectField<int>(
                                  label: 'Employee',
                                  isRequired: true,
                                  hintText: 'Search employees',
                                  panelTitle: 'Select Employee',
                                  searchable: true,
                                  allowClear: false,
                                  enabled: userProvider.isAdmin,
                                  errorText: employeeError
                                      ? 'Please select an employee'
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
                                    commonProvider.addEmployee(match.first);
                                  },
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 20),

                          /// ---------------- Expense Details block ----------------
                          customCardWithHeading(
                            'Expense Details',
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 10),

                                MoboFieldLabel(
                                  "Expense Description",
                                  isRequired: true,
                                ),
                                SizedBox(height: 10),

                                /// description input (your custom widget)
                                textFormSearchListingWidget(
                                  isDark: isDark,
                                  error: descriptionError,
                                  controller:
                                      commonProvider.discriptionController,
                                  readOnly: false,

                                  hintText: "Description",
                                  isLeading: false,
                                  isSearching: true,
                                  onSearchChanged: (_) => setState(() {}),
                                ),

                                const SizedBox(height: 6),
                                Visibility(
                                  visible: descriptionError,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      "Please enter a description",
                                      style: MoboText.normal.copyWith(
                                        color: Colors.red,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),

                                const SizedBox(height: 18),

                                Text(
                                  "Date",
                                  style: GoogleFonts.manrope(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                SizedBox(height: 10),
                                textFormSearchListingWidget(
                                  isDark: isDark,
                                  error: false,
                                  controller: commonProvider.dateController,
                                  readOnly: true,
                                  context: context,
                                  date: true,

                                  hintText: "Date",
                                  isLeading: false,
                                  isSearching: false,
                                ),

                                const SizedBox(height: 20),
                                MoboSingleSelectField<int>(
                                  label: 'Category',
                                  isRequired: true,
                                  hintText: 'Select category',
                                  panelTitle: 'Select Category',
                                  searchable:
                                      commonProvider.categoryList.length > 6,
                                  errorText: categoryError
                                      ? "Please select a category"
                                      : null,
                                  options: commonProvider.categoryList
                                      .map(
                                        (category) => MoboSelectOption<int>(
                                          value: category.id,
                                          label: category.name,
                                        ),
                                      )
                                      .toList(),
                                  selected: commonProvider.selectedCategory?.id,
                                  onChanged: (id) {
                                    // Cleared with the close icon.
                                    if (id == null) {
                                      commonProvider.getSelectedCategory(null);
                                      return;
                                    }
                                    final match = commonProvider.categoryList
                                        .where((c) => c.id == id)
                                        .toList();
                                    if (match.isEmpty) return;
                                    commonProvider.getSelectedCategory(
                                      match.first,
                                    );
                                  },
                                ),

                                const SizedBox(height: 20),

                                Text(
                                  "Paid By",
                                  style: GoogleFonts.manrope(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 20),

                                widget.currentExpense.state == 'draft'
                                    ? Column(
                                        children: [
                                          RadioMenuButton(
                                            value: "company_account",
                                            groupValue:
                                                commonProvider.paidBy.text,
                                            onChanged: (value) {
                                              commonProvider.changePaidBy(
                                                value!,
                                              );
                                            },
                                            child: Text("Company"),
                                          ),
                                          RadioMenuButton(
                                            value: "own_account",
                                            groupValue:
                                                commonProvider.paidBy.text,
                                            onChanged: (value) {
                                              commonProvider.changePaidBy(
                                                value!,
                                              );
                                            },
                                            child: Text("Self"),
                                          ),
                                        ],
                                      )
                                    : Container(
                                        width: double.infinity,
                                        padding: EdgeInsets.all(15),
                                        decoration: BoxDecoration(
                                          // Matches the read-only fields
                                          // around it, which come from
                                          // textFormSearchListingWidget.
                                          color: isDark
                                              ? Colors.grey[800]
                                              : MoboColor.white,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),

                                        child: Text(
                                          commonProvider.paidBy.text,
                                          style: TextStyle(
                                            fontSize: 15,
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                        ),
                                      ),

                                const SizedBox(height: 20),

                                Text(
                                  "Manager",
                                  style: GoogleFonts.manrope(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                SizedBox(height: 10),
                                textFormSearchListingWidget(
                                  isDark: isDark,
                                  error: false,
                                  controller: commonProvider.manager,
                                  readOnly: true,
                                  isLeading: false,
                                  isSearching: false,

                                  hintText: "Manager",
                                ),

                                const SizedBox(height: 10),

                                Text(
                                  "Company",
                                  style: GoogleFonts.manrope(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                textFormSearchListingWidget(
                                  isDark: isDark,
                                  error: false,
                                  readOnly: true,
                                  isLeading: false,
                                  isSearching: true,
                                  controller: commonProvider.company,

                                  hintText: "Company",
                                  trailingIcon: HugeIcon(
                                    icon: HugeIcons.strokeRoundedArrowDown01,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 20),

                          /// ---------------- Price block ----------------
                          customCardWithHeading(
                            'Price',
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 10),

                                MoboFieldLabel(
                                  "Total amount",
                                  isRequired: true,
                                ),
                                SizedBox(height: 10),

                                textFormSearchListingWidget(
                                  isDark: isDark,
                                  error: amountError,
                                  controller: commonProvider.priceController,
                                  readOnly: false,
                                  context: context,
                                  hintText: "Price",
                                  isLeading: false,
                                  isSearching: true,
                                  onSearchChanged: (_) => setState(() {}),
                                ),

                                const SizedBox(height: 6),
                                Visibility(
                                  visible: amountError,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      "Please enter an amount above zero",
                                      style: MoboText.normal.copyWith(
                                        color: Colors.red,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),

                                SizedBox(height: 10),

                                /// The app's standard multi-select, in place
                                /// of the capsule checkbox list — same chips,
                                /// search and panel as every other
                                /// multi-value field.
                                MoboMultiSelectField<int>(
                                  label: 'Tax',
                                  hintText: 'Select taxes',
                                  panelTitle: 'Select Taxes',
                                  searchable:
                                      commonProvider.totalTax.length > 6,
                                  options: commonProvider.totalTax
                                      .map(
                                        (tax) => MoboSelectOption<int>(
                                          value: tax.id,
                                          label: tax.name ?? '',
                                        ),
                                      )
                                      .toList(),
                                  selected: commonProvider.selectedTax
                                      .map((tax) => tax.id)
                                      .toList(),
                                  onChanged: (ids) {
                                    for (final tax in commonProvider.totalTax) {
                                      final isChosen = ids.contains(tax.id);
                                      final wasChosen = commonProvider
                                          .selectedTax
                                          .contains(tax);
                                      if (isChosen && !wasChosen) {
                                        commonProvider.addTax(tax);
                                      } else if (!isChosen && wasChosen) {
                                        commonProvider.removeTax(tax);
                                      }
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 20),

                          customCardWithHeading(
                            'Additional Information',

                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(height: 10),
                                Text(
                                  "Add reciept",
                                  style: GoogleFonts.manrope(
                                    fontSize: 13,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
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
                                                    behavior: SnackBarBehavior
                                                        .floating,
                                                  ),
                                                );
                                              }
                                            },
                                            // The same box as on Create Expense:
                                            // 12 corners, the input fill.
                                            child: Container(
                                              constraints: const BoxConstraints(
                                                minHeight: 50,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 16,
                                                    vertical: 10,
                                                  ),
                                              width: double.infinity,
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(12),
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
                                        onRemove:
                                            expenseProvider.deleteAttachment,
                                      ),
                                SizedBox(height: 10),

                                Text(
                                  "Notes (Optional)",
                                  style: GoogleFonts.manrope(
                                    fontSize: 13,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                SizedBox(height: 20),
                                textFormSearchListingWidget(
                                  isDark: isDark,
                                  error: false,
                                  controller: commonProvider.note,
                                  readOnly: false,
                                  isLeading: false,
                                  isSearching: true,
                                  onSearchChanged: (_) => setState(() {}),
                                  hintText: "Add your comments..",
                                  isItNotes: true,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            );
          },
        ),

        // Pinned under the form rather than scrolled with it, so Update is
        // always on screen however long the form is.
        // The same footer as Create Expense: the flat card surface, 12 above
        // and 16 below the button.
        bottomNavigationBar: Container(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: submitButton(
                onclick: canSave ? () => _save(common, expenseProvider) : null,
                title: "Update Expense",
                isLoading: _saving,
                loadingLabel: 'Updating...',
              ),
            ),
          ),
        ),
      ),
    );
  }

  ///initial calling
  initialCalling() async {
    try {
      final expenseProvider = Provider.of<ExpenseProvider>(
        context,
        listen: false,
      );

      final commonProvider = Provider.of<CommonProvider>(
        context,
        listen: false,
      );

      // The employee comes first, and from here rather than from the details
      // screen, so the screen opens at once and shows its skeleton meanwhile.
      // An administrator edits on the expense's own employee; anyone else is
      // editing their own draft.
      final isAdmin = Provider.of<UserProvider>(context, listen: false).isAdmin;
      try {
        await commonProvider.currentExpenseEmployee(
          selected: isAdmin,
          id: isAdmin ? widget.currentExpense.employeeId[0] : 0,
        );
      } catch (e) {
        if (mounted) {
          CustomSnackbar.showError(
            context,
            "Please check Expense in the selected company",
          );
          Navigator.pop(context);
        }
        return;
      }
      if (!mounted) return;

      await expenseProvider.getExpenseAttachment(widget.currentExpense.id);
      await commonProvider.getFullTax();

      await commonProvider.initialTax(widget.currentExpense.taxIds);

      // `employeeList` starts empty and is otherwise only filled by typing a
      // search, so an admin opening the Employee field would see nothing but
      // the expense's current employee. A plain user's field is locked, so
      // there is nothing to load for them.
      if (!mounted) return;
      if (Provider.of<UserProvider>(context, listen: false).isAdmin) {
        await commonProvider.gettingTypedList('');
      }
    } catch (e) {
      // A part that failed to load is left as it is: the taxes the company
      // list could not supply are carried through unchanged by [_save], and a
      // receipt that did not load is never deleted.
    } finally {
      // Always reached, so a failed load cannot leave the form unsavable
      // for good.
      if (mounted) {
        final common = context.read<CommonProvider>();
        final expense = context.read<ExpenseProvider>();
        setState(() {
          _baseline = _baseline
              .withEmployee(common.selctedEmployee?.id)
              .withLoaded(
                taxIds: common.selectedTax.map((tax) => tax.id),
                attachment: expense.attachment,
              );
          _ready = true;
        });
      }
    }
  }

  /// Asks before leaving a form that has been edited. True to leave.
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

  Future<void> _save(
    CommonProvider commonProvider,
    ExpenseProvider expenseProvider,
  ) async {
    if (_saving) return;

    // Read again here rather than trusted from the build that drew the button,
    // so what is sent is what was checked.
    final snapshot = _snapshot(commonProvider, expenseProvider);
    final employee = commonProvider.selctedEmployee;
    final category = commonProvider.selectedCategory;
    if (!snapshot.isComplete || employee == null || category == null) {
      CustomSnackbar.showWarning(context, "Please check the required fields");
      return;
    }

    setState(() => _saving = true);

    try {
      // Taxes the user was never shown — another company's, or archived — are
      // not in the list, so their absence from the selection is not a request
      // to remove them.
      final offered = commonProvider.totalTax.map((tax) => tax.id).toSet();
      final unseenTaxIds = widget.currentExpense.taxIds.whereType<int>().where(
        (id) => !offered.contains(id),
      );

      final newExpense = widget.currentExpense.copyWith(
        employeeId: [employee.id, employee.name],
        description: commonProvider.note.text.trim(),
        name: snapshot.description,
        date: commonProvider.dateController.text,
        productId: [category.id, category.name],
        paymentMode: snapshot.paidBy,
        totalAmount: snapshot.amount,
        taxIds: [
          ...commonProvider.selectedTax.map((tax) => tax.id),
          ...unseenTaxIds,
        ],
      );

      // The update button shows the loading state for the write and the
      // refresh, and clears in `finally` however they end.
      final saved = await expenseProvider.updateExpense(
        newExpense,
        gettingAttachment: expenseProvider.attachment,
      );

      // The expense is already saved, so a refresh that fails must not
      // turn the result into a failure.
      if (saved && mounted) {
        try {
          await refreshAfterExpenseChange(context);
        } catch (_) {}
      }

      if (!mounted) return;

      if (!saved) {
        CustomSnackbar.showError(
          context,
          "Could not update the expense. Please try again.",
        );
        return;
      }

      CustomSnackbar.showSuccess(context, "Expense updated successfully");

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => HomeScreen()),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(
          context,
          "Could not update the expense. Please try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The employee dropdown's options, with an avatar leading each name.
  ///
  /// [CommonProvider.employeeList] holds the company's employees (loaded on
  /// open for an admin) or whoever they have since searched for. The expense's
  /// current employee is always listed first, followed by the rest; it is
  /// added in when the list doesn't (yet) include it, and not repeated when it
  /// does.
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

/// Mirrors the edit form: four section cards (employee; expense details;
/// payment info; price, tax and receipt), each a title, divider and labelled
/// inputs, followed by the bottom action button.
class _EditExpenseSkeleton extends StatelessWidget {
  const _EditExpenseSkeleton();

  Widget _field({double labelWidth = 90, double height = 48}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ShimmerLine(width: labelWidth, height: 12),
      const SizedBox(height: 10),
      ShimmerBox(height: height, borderRadius: BorderRadius.circular(12)),
    ],
  );

  Widget _card(String _, double titleWidth, List<Widget> fields) {
    final children = <Widget>[
      const SizedBox(height: 10),
      ShimmerLine(width: titleWidth, height: 18),
      const SizedBox(height: 10),
      const ShimmerBox(height: 1, borderRadius: BorderRadius.zero),
      const SizedBox(height: 10),
    ];
    for (var i = 0; i < fields.length; i++) {
      if (i > 0) children.add(const SizedBox(height: 18));
      children.add(fields[i]);
    }
    children.add(const SizedBox(height: 10));
    return ShimmerCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(MoboRadius.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _card('employee', 140, [_field(labelWidth: 70)]),
        _card('details', 130, [
          _field(labelWidth: 130),
          _field(labelWidth: 40),
          _field(labelWidth: 65),
        ]),
        _card('payment', 120, [
          _field(labelWidth: 60, height: 44),
          _field(labelWidth: 70),
          _field(labelWidth: 70),
        ]),
        _card('price', 80, [
          _field(labelWidth: 100),
          _field(labelWidth: 30),
          _field(labelWidth: 85, height: 90),
        ]),
        const SizedBox(height: 10),
        ShimmerBox(
          height: 52,
          borderRadius: BorderRadius.circular(MoboRadius.button),
        ),
      ],
    );
  }
}
