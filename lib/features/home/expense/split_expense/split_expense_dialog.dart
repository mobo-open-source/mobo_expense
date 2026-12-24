import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../model/split_list_model.dart';
import '../../../../provider/common_provider.dart';
import '../../../../provider/expense_provider.dart';
import '../../../../services/expense_services.dart';
import '../../../../shared/widgets/forms/mobo_field_shell.dart';
import '../../../../shared/widgets/forms/mobo_select_field.dart';
import '../../../../shared/widgets/forms/mobo_text_field.dart';
import '../../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../helper/expense_refresh.dart';

/// Odoo's expense split wizard.
///
/// Mirrors what `hr.expense.split.wizard`'s own form does on 17, 18 and 19 —
/// the wizard is identical across all three:
///
/// * each line carries a description, an employee and an amount, all editable;
/// * lines can be added and removed, as the wizard's one2many is `editable`;
/// * the lines must add back up to the original amount. That rule is the
///   wizard's `split_possible`, and Odoo enforces it only by disabling its own
///   button — `action_split_expense` performs no server-side check — so a
///   client that does not check it writes expenses that do not sum to the
///   original.
Future<bool> showSplitExpenseDialog(
  BuildContext context, {
  required String expenseName,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,

    /// §19: the inner container supplies the real background and radius.
    backgroundColor: Colors.transparent,
    builder: (_) => _SplitExpenseSheet(expenseName: expenseName),
  );
  return result ?? false;
}

class _SplitExpenseSheet extends StatefulWidget {
  const _SplitExpenseSheet({required this.expenseName});

  final String expenseName;

  @override
  State<_SplitExpenseSheet> createState() => _SplitExpenseSheetState();
}

class _SplitExpenseSheetState extends State<_SplitExpenseSheet> {
  bool _busy = false;

  /// True while the split itself is running, so the Split button shows its
  /// loading state (as opposed to add/remove line, which only disable).
  bool _splitting = false;

  /// Set once the user has tried to split, so "Employee required" appears on
  /// submit rather than accusing a freshly opened form of being wrong.
  bool _showErrors = false;

  /// The amount fields this sheet is listening to.
  ///
  /// Tracked here rather than re-read from the provider on the way out:
  /// `dispose` runs after the element is deactivated, where looking up an
  /// ancestor — and so `context.read` — is not allowed.
  final Set<TextEditingController> _watched = {};

  @override
  void initState() {
    super.initState();
    for (final line in context.read<ExpenseProvider>().splitExpenseList) {
      _watch(line.amountController);
    }
  }

  @override
  void dispose() {
    for (final controller in _watched) {
      controller.removeListener(_onAmountChanged);
    }
    _watched.clear();
    super.dispose();
  }

  void _watch(TextEditingController controller) {
    if (_watched.add(controller)) {
      controller.addListener(_onAmountChanged);
    }
  }

  void _unwatch(TextEditingController controller) {
    if (_watched.remove(controller)) {
      controller.removeListener(_onAmountChanged);
    }
  }

  void _onAmountChanged() {
    if (mounted) setState(() {});
  }

  List<SplitExpense> get _lines =>
      context.read<ExpenseProvider>().splitExpenseList;

  double get _splitTotal =>
      _lines.fold<double>(0, (sum, line) => sum + line.typedAmount);

  double get _originalAmount =>
      context.read<ExpenseProvider>().splitOriginalAmount;

  double get _difference => _splitTotal - _originalAmount;

  /// Local mirror of the wizard's `split_possible`, rounded the way the amounts
  /// are displayed. The server stays the authority — [_submit] re-reads the real
  /// flag before splitting — but this is what keeps the button honest while the
  /// user is typing.
  bool get _balanced => (_difference.abs() * 100).round() == 0;

  bool get _allEmployeesChosen => _lines.every((line) => line.hasEmployee);

  bool get _canSplit => _balanced && _allEmployeesChosen && !_busy;

  /// Splits the remainder onto this line, so balancing is one tap rather than
  /// mental arithmetic.
  void _fillRemainder(SplitExpense line) {
    final others = _lines
        .where((other) => other.id != line.id)
        .fold<double>(0, (sum, other) => sum + other.typedAmount);
    final remainder = _originalAmount - others;
    line.amountController.text = remainder <= 0
        ? '0'
        : remainder.toStringAsFixed(2);
  }

  Future<void> _addLine() async {
    final provider = context.read<ExpenseProvider>();
    setState(() => _busy = true);
    try {
      await provider.addSplitLine();
      _watch(provider.splitExpenseList.last.amountController);
    } catch (e) {
      if (mounted) CustomSnackbar.showError(context, _messageOf(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeLine(SplitExpense line) async {
    final provider = context.read<ExpenseProvider>();

    /// Detached before the provider disposes the controller.
    _unwatch(line.amountController);
    setState(() => _busy = true);
    try {
      await provider.removeSplitLine(line);
    } catch (e) {
      if (mounted) CustomSnackbar.showError(context, _messageOf(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    setState(() => _showErrors = true);
    if (_splitting || !_canSplit) return;

    final provider = context.read<ExpenseProvider>();
    final navigator = Navigator.of(context);

    for (final line in provider.splitExpenseList) {
      line.syncFromControllers();
    }

    setState(() {
      _busy = true;
      _splitting = true;
    });

    try {
      final services = ExpenseServices();
      await services.editingSplitLines(provider.splitExpenseList);

      /// The wizard recomputes `split_possible` from what was just written, so
      /// this catches any rounding the client and server disagree about before
      /// an unbalanced split is created.
      if (!await services.isSplitPossible(provider.wizardId)) {
        if (!mounted) return;
        CustomSnackbar.showError(
          context,
          "The split amounts don't add up to the original amount.",
        );
        return;
      }

      await services.submitSplitting(provider.wizardId);
      // A split replaces one expense with several, which moves the dashboard
      // totals and every report as much as the list.
      await refreshAfterExpenseChange(context);

      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      CustomSnackbar.showError(context, _messageOf(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _splitting = false;
        });
      }
    }
  }

  String _messageOf(Object e) =>
      e.toString().split('message:').last.split(',').first.trim();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Consumer<ExpenseProvider>(
      builder: (context, provider, _) {
        final lines = provider.splitExpenseList;

        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.9,
            ),
            decoration: BoxDecoration(
              /// §19: bottom sheets are top-rounded only, at radius 16.
              ///
              /// Dark mode stacks three surfaces — sheet, card, then field —
              /// so the fields inside a card stay readable. The guide's card
              /// and field fills are both `grey[850]`, which is invisible when
              /// one is nested in the other, so the sheet drops to the darker
              /// scaffold token and the cards take the surface one.
              color: isDark ? AppTheme.darkScaffoldBackground : Colors.grey[50],
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dragHandle(isDark),
                _header(isDark),
                _summary(isDark),
                Flexible(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    shrinkWrap: true,
                    itemCount: lines.length,
                    itemBuilder: (context, index) => _lineCard(
                      lines[index],
                      index,
                      isDark,
                      canRemove: lines.length > 1,
                    ),
                  ),
                ),
                _addLineButton(isDark),
                _footer(isDark),
              ],
            ),
          ),
        );
      },
    );
  }

  /// §19: centred 40×4 bar, radius 2, 12 above and 8 below.
  Widget _dragHandle(bool isDark) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Container(
      height: 4,
      width: 40,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[700] : Colors.grey[300],
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );

  Widget _header(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 16),
      child: Row(
        children: [
          /// §16: tinted icon circle, 46×46, icon 22 at the semantic colour.
          Container(
            height: 46,
            width: 46,
            // Centred, so the icon keeps its own size: a Container with no
            // alignment hands its child tight 46x46 constraints, which made
            // the icon fill the whole circle whatever `size` said.
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedPathfinderDivide,
              color: AppTheme.primaryColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Split Expense',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.expenseName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: moboTextSecondary(isDark),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            icon: Icon(Icons.close, color: moboTextSecondary(isDark)),
          ),
        ],
      ),
    );
  }

  /// Original, running total and the gap between them — the same three numbers
  /// Odoo's wizard shows in its subtotal footer, on the §8 card recipe.
  Widget _summary(bool isDark) {
    final balanced = _balanced;
    final statusColor = balanced ? StatusColors.green : StatusColors.red;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
          width: 0.5,
        ),
        boxShadow: const [AppShadows.cardShadow],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Original amount',
                  style: TextStyle(
                    fontSize: 13,
                    color: moboTextSecondary(isDark),
                  ),
                ),
              ),
              Text(
                _originalAmount.toStringAsFixed(2),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: moboTextPrimary(isDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Split total',
                  style: TextStyle(
                    fontSize: 13,
                    color: moboTextSecondary(isDark),
                  ),
                ),
              ),
              Text(
                _splitTotal.toStringAsFixed(2),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: balanced ? moboTextPrimary(isDark) : StatusColors.red,
                ),
              ),
              const SizedBox(width: 10),

              /// §10 status badge — balanced reads as a completed state.
              StatusColors.buildStatusBadge(
                context,
                balanced
                    ? 'Balanced'
                    : _difference > 0
                    ? 'Over by ${_difference.abs().toStringAsFixed(2)}'
                    : 'Short ${_difference.abs().toStringAsFixed(2)}',
                statusColor,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _lineCard(
    SplitExpense line,
    int index,
    bool isDark, {
    required bool canRemove,
  }) {
    /// §8 canonical flat card.
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
          width: 0.5,
        ),
        boxShadow: const [AppShadows.cardShadow],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Split ${index + 1}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const Spacer(),
                if (canRemove)
                  InkWell(
                    onTap: _busy ? null : () => _removeLine(line),
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      // The Events delete icon: the stroke bin, in the error red.
                      child: const HugeIcon(
                        icon: HugeIcons.strokeRoundedDelete02,
                        size: 17,
                        color: moboErrorRed,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            MoboTextField(
              controller: line.nameController,
              label: 'Description',
              hintText: 'What this share is for',
            ),
            const SizedBox(height: 14),

            /// The app's standard select field, searched on the server the way
            /// every other employee picker in the app is.
            MoboSingleSelectField<int>(
              label: 'Employee',
              isRequired: true,
              hintText: 'Search employees',
              panelTitle: 'Select Employee',
              searchable: true,
              allowClear: false,
              onSearchChanged: (value) =>
                  context.read<CommonProvider>().gettingTypedList(value),
              options: _employeeOptions(line),
              selected: line.employeeId,
              errorText: _showErrors && !line.hasEmployee
                  ? 'Employee is required'
                  : null,
              onChanged: (id) {
                if (id == null) return;
                final match = context.read<CommonProvider>().employeeList.where(
                  (employee) => employee.id == id,
                );
                setState(() {
                  line.selectEmployee(
                    id: id,
                    name: match.isEmpty ? '' : match.first.name,
                  );
                });
              },
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: MoboTextField(
                    controller: line.amountController,
                    label: 'Amount',
                    hintText: '0.00',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*[.,]?\d{0,2}'),
                      ),
                    ],

                    /// Odoo locks the amount when the category carries a fixed
                    /// cost.
                    readOnly: line.productHasCost,
                    helperText: line.productHasCost
                        ? 'Set by the category price'
                        : null,
                  ),
                ),
                if (!line.productHasCost && !_balanced) ...[
                  const SizedBox(width: 10),
                  _fillRemainderButton(line),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// §5 pill button — a tertiary convenience action.
  Widget _fillRemainderButton(SplitExpense line) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: _busy ? null : () => _fillRemainder(line),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            /// `moboPrimaryTint` is a light-mode wash; dark uses the same
            /// alpha-over-primary the select panel uses for a selected row.
            color: isDark
                ? AppTheme.primaryColor.withValues(alpha: 0.18)
                : moboPrimaryTint,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.primaryColor.withValues(alpha: 0.35),
            ),
          ),
          child: const Text(
            'Balance',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.primaryColor,
            ),
          ),
        ),
      ),
    );
  }

  List<MoboSelectOption<int>> _employeeOptions(SplitExpense line) {
    final options = context
        .watch<CommonProvider>()
        .employeeList
        .map(
          (employee) =>
              MoboSelectOption<int>(value: employee.id, label: employee.name),
        )
        .toList();

    /// The chosen employee may not be in the latest search results, and the
    /// field needs the option to render the closed value.
    final chosen = line.employeeId;
    if (chosen != null && !options.any((o) => o.value == chosen)) {
      options.insert(
        0,
        MoboSelectOption<int>(value: chosen, label: line.employeeName ?? ''),
      );
    }
    return options;
  }

  Widget _addLineButton(bool isDark) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: TextButton.icon(
          onPressed: _busy ? null : _addLine,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text(
            'Add a line',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.primaryColor,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
        ),
      ),
    );
  }

  /// §5 two-button footer: Outlined cancel, filled confirm, both 48 high.
  Widget _footer(bool isDark) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: _busy ? null : () => Navigator.pop(context, false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryColor,
                  // Cancel is inert while the split runs, but stays brand red
                  // rather than turning grey (its border already does).
                  disabledForegroundColor: AppTheme.primaryColor,
                  side: const BorderSide(
                    color: AppTheme.primaryColor,
                    width: 1.5,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Cancel',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 48,
              child: ElevatedButton(
                key: const Key('split'),

                /// Disabled until the lines balance, exactly as Odoo disables
                /// its own Split button while `split_possible` is false.
                onPressed: _canSplit ? _submit : null,
                style: ElevatedButton.styleFrom(
                  elevation: 0,
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: _splitting
                      ? AppTheme.primaryColor
                      : isDark
                      ? Colors.grey[700]
                      : Colors.grey[300],
                  disabledForegroundColor: _splitting
                      ? Colors.white
                      : isDark
                      ? Colors.grey[400]
                      : Colors.grey[500],
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _splitting
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          LoadingAnimationWidget.staggeredDotsWave(
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Splitting...',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      )
                    : const Text(
                        'Split',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
