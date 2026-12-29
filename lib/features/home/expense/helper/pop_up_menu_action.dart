import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/constants.dart';
import '../../../../core/services/odoo_session_manager.dart';
import '../../../../core/utils/dialog_box_text_field.dart';
import '../../../../core/utils/error/custom_error_dailog.dart';
import '../../../../core/utils/error/error_detectort.dart';
import '../../../../core/utils/odoo_version.dart';
import '../../../../core/utils/show_back_dialog.dart';
import '../../../../core/widgets/dialog_box.dart';
import '../../../../core/widgets/textform_search_listing.dart';
import '../../../../model/journal_model.dart';
import '../../../../provider/expense_provider.dart';
import '../../../../services/expense_services.dart';
import '../../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../home_screen.dart';
import '../split_expense/split_expense_dialog.dart';
import 'expense_refresh.dart';

/// Runs the popup-menu entry [value] against the right Odoo model and method
/// for the connected server.
///
/// [sheetState] is the `hr.expense.sheet` state on Odoo 17/18, which the
/// detail screen already fetches for approved expenses. It is what tells an
/// approved-but-unposted report from a posted one — a distinction Odoo 17
/// needs, because there resetting is two different methods.
gettingSelected(
  String value,
  BuildContext context,
  Expense expense, {
  String? sheetState,
}) async {
  final expenseProvider = Provider.of<ExpenseProvider>(context, listen: false);
  final expenseServices = ExpenseServices();

  final formKey = GlobalKey<FormState>();

  /// Shows [e] in the standard error dialog.
  void showError(Object e) {
    final errorType = detectErrorType(e);

    final errorMessage = e
        .toString()
        .split("message:")
        .last
        .split(",")
        .first
        .trim();

    CustomErrorDialog.show(context, errorType, message: errorMessage);
  }

  ///delete case
  if (value == "delete") {
    await showBackDialog(
      context,
      title: 'Delete Expense?',
      subtitle:
          "Are you sure you want to delete ${expense.name} expense?This action is permanent and cannot be undone",
      leftButtonName: "Cancel",
      rightButtonName: "Delete",
      loadingLabel: 'Deleting...',
      onConfirm: () async {
        try {
          final result = await expenseProvider.deleteExpense(expense.id);

          if (result) {
            await refreshAfterExpenseChange(context);
            CustomSnackbar.showSuccess(context, "deleted Successfully ");

            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => HomeScreen()),
              (Route<dynamic> route) => false,
            );
          } else {
            CustomSnackbar.showError(context, "Server issue");
          }
        } catch (e) {
          showError(e);
        }
      },
    );
  } else if (value == 'report') {
    await showBackDialog(
      context,
      title: 'Create report?',
      subtitle: "Are you sure you want to Create ${expense.name}?",
      leftButtonName: "Cancel",
      rightButtonName: "Create",
      loadingLabel: 'Submitting...',
      onConfirm: () async {
        try {
          final result = await expenseProvider.buttonAction(
            'action_submit_expenses',
            'hr.expense',
            expense.id,
          );
          if (result) {
            await refreshAfterExpenseChange(context);
            CustomSnackbar.showSuccess(
              context,
              "Expense State updated Successfully",
            );
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => HomeScreen()),
              (Route<dynamic> route) => false,
            );
          } else {
            CustomSnackbar.showError(
              context,
              "Expense State not Succesfully updated",
            );
          }
        } catch (e) {
          showError(e);
        }
      },
    );
  } else if (value == 'submit') {
    await showBackDialog(
      context,
      title: 'Submit Expense?',
      subtitle: "Are you sure you want to Submit ${expense.name}?",
      leftButtonName: "Cancel",
      rightButtonName: "Submit",
      loadingLabel: 'Submitting...',
      onConfirm: () async {
        try {
          final version = Provider.of<ExpenseProvider>(
            context,
            listen: false,
          ).odooVersion;

          if (OdooVersion.isAtLeast(version, 19)) {
            final result = await expenseProvider.buttonAction(
              'action_submit',
              'hr.expense',
              expense.id,
            );
            if (result) {
              await refreshAfterExpenseChange(context);

              CustomSnackbar.showSuccess(
                context,
                "Expense State updated Successfully",
              );
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => HomeScreen()),
                (Route<dynamic> route) => false,
              );
            } else {
              CustomSnackbar.showError(
                context,
                "Expense State not Succesfully updated",
              );
            }
          } else {
            final id = await expenseServices.gettingIdExpenseSheet(expense.id);

            final result = await expenseProvider.buttonAction(
              'action_submit_sheet',
              'hr.expense.sheet',
              id,
            );
            if (result) {
              await refreshAfterExpenseChange(context);
              CustomSnackbar.showSuccess(
                context,
                "Expense State updated Successfully",
              );
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => HomeScreen()),
                (Route<dynamic> route) => false,
              );
            } else {
              CustomSnackbar.showError(
                context,
                "Expense State not Succesfully updated",
              );
            }
          }
        } catch (e) {
          showError(e);
        }
      },
    );
  } else if (value == 'approve') {
    // Set when Odoo answers with its duplicate-confirmation wizard rather than
    // approving; the second dialog below then confirms it.
    dynamic wizardAction;

    Future<void> finishApproval() async {
      await refreshAfterExpenseChange(context);

      CustomSnackbar.showSuccess(context, "Expense State updated Successfully");
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => HomeScreen()),
        (Route<dynamic> route) => false,
      );
    }

    final confirm = await showBackDialog(
      context,
      title: 'Submit Approve?',
      subtitle: "Are you sure you want to Approve ${expense.name}?",
      leftButtonName: "Cancel",
      rightButtonName: "Approve",
      loadingLabel: 'Approving...',
      onConfirm: () async {
        try {
          final version = Provider.of<ExpenseProvider>(
            context,
            listen: false,
          ).odooVersion;

          // Odoo 19 approves the expense itself; 17 and 18 approve the report
          // the expense sits on.
          final isOdoo19OrLater = OdooVersion.isAtLeast(version, 19);
          final int targetId = isOdoo19OrLater
              ? expense.id
              : await expenseServices.gettingIdExpenseSheet(expense.id);

          wizardAction = await expenseProvider.approveAction(
            isOdoo19OrLater
                ? 'action_approve'
                : 'action_approve_expense_sheets',
            isOdoo19OrLater ? 'hr.expense' : 'hr.expense.sheet',
            targetId,
          );

          // Odoo answered with its duplicate-confirmation wizard rather than
          // approving. Reporting success here would be a lie: the expense is
          // still waiting for approval until that wizard is confirmed.
          if (wizardAction == null) {
            await finishApproval();
          }
        } catch (e) {
          wizardAction = null;
          showError(e);
        }
      },
    );

    if (confirm && wizardAction != null && context.mounted) {
      await showBackDialog(
        context,
        title: 'Similar Expense Found',
        subtitle:
            "Odoo found an expense that looks like a duplicate of "
            "${expense.name}. Approve it anyway?",
        leftButtonName: "Cancel",
        rightButtonName: "Approve",
        loadingLabel: 'Approving...',
        onConfirm: () async {
          try {
            await expenseProvider.approveDuplicates(wizardAction);
            await finishApproval();
          } catch (e) {
            showError(e);
          }
        },
      );
    }
  } else if (value == 'reset') {
    await showBackDialog(
      context,
      title: 'Submit Reset?',
      subtitle: "Are you sure you want to Rest ${expense.name}?",
      leftButtonName: "Cancel",
      rightButtonName: "Reset",
      loadingLabel: 'Resetting...',
      onConfirm: () async {
        try {
          final version = Provider.of<ExpenseProvider>(
            context,
            listen: false,
          ).odooVersion;
          if (OdooVersion.isAtLeast(version, 19)) {
            final result = await expenseProvider.buttonAction(
              'action_reset',
              'hr.expense',
              expense.id,
            );
            if (result) {
              await refreshAfterExpenseChange(context);
              CustomSnackbar.showSuccess(
                context,
                "Expense State updated Successfully",
              );
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => HomeScreen()),
                (Route<dynamic> route) => false,
              );
            } else {
              CustomSnackbar.showError(
                context,
                "Expense State not Succesfully updated",
              );
            }
          } else {
            final id = await expenseServices.gettingIdExpenseSheet(expense.id);

            // Odoo 18 merged both resets into `action_reset_expense_sheets`.
            // Odoo 17 keeps them apart: `action_reset_approval_expense_sheets`
            // walks a submitted, approved or refused report back to draft, while
            // `action_reset_expense_sheets` is only for a posted one, because it
            // also reverses the journal entries.
            final isOdoo17 = OdooVersion.isExactly(version, 17);
            final isPostedReport = sheetState == 'post';
            final method = isOdoo17 && !isPostedReport
                ? 'action_reset_approval_expense_sheets'
                : 'action_reset_expense_sheets';

            final result = await expenseProvider.buttonAction(
              method,
              'hr.expense.sheet',
              id,
            );
            if (result) {
              expenseProvider.emptyApproval();
              await refreshAfterExpenseChange(context);
              CustomSnackbar.showSuccess(
                context,
                "Expense State updated Successfully",
              );
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => HomeScreen()),
                (Route<dynamic> route) => false,
              );
            } else {
              CustomSnackbar.showError(
                context,
                "Expense State not Succesfully updated",
              );
            }
          }
        } catch (e) {
          showError(e);
        }
      },
    );
  } else if (value == 'refuse') {
    bool confirm = await showBackDialog(
      context,
      title: 'Submit Refuse?',
      subtitle: "Are you sure you want to Refuse ${expense.name}?",
      leftButtonName: "Cancel",
      rightButtonName: "Refuse",
      function: () {
        Navigator.pop(context, true);
      },
    );

    if (confirm) {
      expenseProvider.clearRefuseReason();

      await dialogBoxWithTextField(
        context,
        formKey,
        expenseProvider.refuseReasonController,
        loadingLabel: 'Refusing...',
        () async {
          if (formKey.currentState!.validate()) {
            final reason = expenseProvider.refuseReasonController.text.trim();

            final version = Provider.of<ExpenseProvider>(
              context,
              listen: false,
            ).odooVersion;

            try {
              if (OdooVersion.isAtLeast(version, 19)) {
                await expenseProvider.refuseAction(expense.id, context, reason);
              } else {
                final id = await expenseServices.gettingIdExpenseSheet(
                  expense.id,
                );

                await expenseProvider.refuseAction(id, context, reason);
              }
            } catch (e) {
              // Close the reason dialog first, then explain what went wrong.
              if (context.mounted) Navigator.pop(context);
              showError(e);
            }
          }
        },
      );
    }
  } else if (value == 'postJournal') {
    try {
      await expenseProvider.gettingPurchaseJournal();

      // Reported here rather than left to an index-out-of-range further down:
      // a company with no purchase journal cannot post at all, and that is
      // worth saying plainly.
      final hasJournal = await expenseProvider.initialJournal();
      if (!hasJournal) {
        if (!context.mounted) return;
        CustomSnackbar.showWarning(
          context,
          "No purchase journal found. Please configure one for this company.",
        );
        return;
      }
      expenseProvider.changeErrorJournal(false);

      if (expense.paymentMode == 'own_account') {
        final version = Provider.of<ExpenseProvider>(
          context,
          listen: false,
        ).odooVersion;

        if (OdooVersion.isAtLeast(version, 19)) {
          bool confirm = await showBackDialog(
            context,
            title: 'Submit Journal?',
            subtitle: "Are you sure you want to Post Journal ${expense.name}?",
            leftButtonName: "Cancel",
            rightButtonName: "Post",
            function: () {
              Navigator.pop(context, true);
            },
          );

          if (confirm) {
            final isDark = Theme.of(context).brightness == Brightness.dark;

            dialogBox(
              context,
              "Post Expenses",
              HugeIcon(icon: HugeIcons.strokeRoundedBook04, color: Colors.red),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 10),

                  SizedBox(
                    width: double.infinity,
                    child: DropdownMenu<JournalModel>(
                      label: Text("Journal", style: MoboText.h4),
                      // The field itself shows the preselected journal; the
                      // label used to carry its name instead, so it read
                      // "Purchases" rather than saying what the field is.
                      initialSelection: expenseProvider.selectedJournal,
                      textStyle: MoboText.h4.copyWith(
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      width: double.infinity,
                      inputDecorationTheme: const InputDecorationTheme(
                        border: OutlineInputBorder(),
                      ),
                      onSelected: (value) {
                        expenseProvider.changeErrorJournal(false);
                        expenseProvider.selectedJournal = value;
                      },

                      menuStyle: MenuStyle(
                        backgroundColor: WidgetStateProperty.all(
                          isDark ? const Color(0xFF2B2D33) : MoboColor.white,
                        ),
                        minimumSize: WidgetStateProperty.all(Size(300, 200)),
                        maximumSize: WidgetStateProperty.all(Size(300, 400)),
                      ),

                      dropdownMenuEntries: expenseProvider.totalJournal.map((
                        journal,
                      ) {
                        return DropdownMenuEntry<JournalModel>(
                          value: journal,
                          label: journal.displayName ?? '',
                          style: ButtonStyle(
                            foregroundColor: WidgetStateProperty.all(
                              isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  SizedBox(height: 10),
                  textFormSearchListingWidget(
                    isDark: isDark,
                    error: false,
                    controller: expenseProvider.journalDateController,
                    readOnly: true,
                    context: context,
                    date: true,
                    icon: HugeIcon(icon: HugeIcons.strokeRoundedDateTime),
                    hintText: "Date",
                    isLeading: false,
                    isSearching: false,
                  ),
                  SizedBox(height: 10),

                  dialogActionButtons(
                    context,
                    cancelKey: Key("post_cancel"),
                    cancelLabel: "Cancel",
                    onCancel: () {
                      Navigator.pop(context, false);
                    },
                    confirmKey: Key("post_confirm"),
                    confirmLabel: "Post",
                    loadingLabel: 'Posting...',
                    onConfirm: () async {
                      // Set when the work failed, so the form is closed (on
                      // success the navigation below removes it).
                      String? failure;
                      try {
                        final result = await expenseProvider.postJournalAction(
                          expense.id,
                          expenseProvider.selectedJournal!.id!,
                          expenseProvider.journalDateController.text,
                        );

                        if (result) {
                          await refreshAfterExpenseChange(context);

                          CustomSnackbar.showSuccess(
                            context,
                            ' Successfully Posted journal',
                          );

                          Navigator.pushAndRemoveUntil(
                            context,
                            MaterialPageRoute(
                              builder: (context) => HomeScreen(),
                            ),
                            (Route<dynamic> route) => false,
                          );
                        } else {
                          failure = "Error  in the Posting Journal";
                        }
                      } catch (e) {
                        failure =
                            '${e.toString().split("message:").last.split(",").first.trim()}';
                      }

                      if (failure != null) {
                        if (context.mounted) Navigator.pop(context);
                        if (context.mounted) {
                          CustomSnackbar.showError(context, failure);
                        }
                      }
                    },
                  ),
                ],
              ),
            );
          }
        } else {
          await showBackDialog(
            context,
            title: 'Submit Journal?',
            subtitle: "Are you sure you want to Post Journal ${expense.name}?",
            leftButtonName: "Cancel",
            rightButtonName: "Post",
            loadingLabel: 'Posting...',
            onConfirm: () async {
              try {
                final id = await expenseServices.gettingIdExpenseSheet(
                  expense.id,
                );

                // Odoo 17 named this `action_sheet_move_create`; 18 renamed it
                // to `action_sheet_move_post`.
                final result = await expenseProvider.buttonAction(
                  OdooVersion.isExactly(version, 17)
                      ? 'action_sheet_move_create'
                      : 'action_sheet_move_post',
                  'hr.expense.sheet',
                  id,
                );
                if (result) {
                  await refreshAfterExpenseChange(context);
                  CustomSnackbar.showSuccess(
                    context,
                    "Expense State updated Successfully",
                  );
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (_) => HomeScreen()),
                    (Route<dynamic> route) => false,
                  );
                } else {
                  CustomSnackbar.showError(
                    context,
                    "Expense State not Succesfully updated",
                  );
                }
              } catch (e) {
                // The 17 branch reported failures as a snackbar and the 18
                // branch as the error dialog; both are kept.
                if (OdooVersion.isExactly(version, 17)) {
                  CustomSnackbar.showError(
                    context,
                    '${e.toString().split("message:").last.split(",").first.trim()}',
                  );
                } else {
                  showError(e);
                }
              }
            },
          );
        }
      } else {
        dialogBox(
          context,
          "Post Expense",
          HugeIcon(
            icon: HugeIcons.strokeRoundedBook04,
            color: Colors.amber.shade700,
          ),
          Column(
            children: [
              Text(
                "Are you sure you want to post journal?",
                style: TextStyle(color: Colors.black),
              ),
              SizedBox(height: 20),
              dialogActionButtons(
                context,
                cancelLabel: "cancel",
                onCancel: () {
                  Navigator.pop(context, false);
                },
                confirmLabel: "Post",
                loadingLabel: 'Posting...',
                onConfirm: () async {
                  try {
                    final session =
                        await OdooSessionManager.getCurrentSession();

                    final version = session!.odooMajorVersion?.toString() ?? '';

                    if (OdooVersion.isAtLeast(version, 19)) {
                      // A company-paid expense posts straight through
                      // `action_post`: Odoo creates and posts the payment
                      // itself, with no journal or date to choose, so
                      // neither is read here.
                      final result = await expenseProvider.postJournalAction(
                        expense.id,
                        expenseProvider.selectedJournal?.id ?? 0,
                        expenseProvider.journalDateController.text,
                        isPaidBySelf: false,
                      );
                      if (result) {
                        await refreshAfterExpenseChange(context);

                        CustomSnackbar.showSuccess(
                          context,
                          ' Successfully Posted journal',
                        );

                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(builder: (context) => HomeScreen()),
                          (Route<dynamic> route) => false,
                        );
                      } else {
                        if (context.mounted) Navigator.pop(context);
                        if (context.mounted) {
                          CustomSnackbar.showError(
                            context,
                            "Error in the post Journal",
                          );
                        }
                      }
                    } else {
                      final id = await expenseServices.gettingIdExpenseSheet(
                        expense.id,
                      );
                      // Odoo 17 named this `action_sheet_move_create`; 18
                      // renamed it to `action_sheet_move_post`.
                      final result = await expenseProvider.buttonAction(
                        OdooVersion.isExactly(version, 17)
                            ? 'action_sheet_move_create'
                            : 'action_sheet_move_post',
                        'hr.expense.sheet',
                        id,
                      );
                      if (result) {
                        await refreshAfterExpenseChange(context);
                        CustomSnackbar.showSuccess(
                          context,
                          "Expense State updated Successfully",
                        );
                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(builder: (_) => HomeScreen()),
                          (Route<dynamic> route) => false,
                        );
                      } else {
                        if (context.mounted) Navigator.pop(context);
                        if (context.mounted) {
                          CustomSnackbar.showError(
                            context,
                            "Expense State not Succesfully updated",
                          );
                        }
                      }
                    }
                  } catch (e) {
                    if (context.mounted) Navigator.pop(context);
                    if (context.mounted) showError(e);
                  }
                },
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (expenseProvider.totalJournal.isEmpty) {
        CustomSnackbar.showWarning(
          context,
          "Journal is Empty so please ensure the company have journal",
        );
        return;
      }

      showError(e);
    }
  } else if (value == 'split') {
    var splitOpened = false;
    await showBackDialog(
      context,
      title: 'Split Expense?',
      subtitle: "Are you sure you want to Split ${expense.name} expense?",
      leftButtonName: "Cancel",
      rightButtonName: "Split",
      loadingLabel: 'Opening...',
      onConfirm: () async {
        try {
          await expenseProvider.splitExpense(expense.id);
          splitOpened = true;
        } catch (e) {
          // Odoo 19 refuses to open the wizard for an expense that is already
          // posted or that the user may not edit, and its message is the only
          // thing that explains why — so the dialog is not opened on top of it.
          showError(e);
        }
      },
    );
    if (!splitOpened || !context.mounted) return;

    final didSplit = await showSplitExpenseDialog(
      context,
      expenseName: expense.name,
    );

    if (didSplit && context.mounted) {
      CustomSnackbar.showSuccess(context, 'Split successful');
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => HomeScreen()),
        (_) => false,
      );
    }
  }
}
