import 'package:flutter/material.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/services/expense_services.dart';

import '../core/utils/snackbar.dart';

/// The sibling expenses produced by one split.
///
/// Odoo 19 only — `action_open_split_expense` and the `split_expense_origin_id`
/// it searches on do not exist on 17 or 18, which have no way to relate an
/// expense back to the split it came from.
class SplitExpenseProvider extends ChangeNotifier {
  bool isLoading = false;

  /// False until the first load finishes, so the empty state cannot render on
  /// the frame before the fetch starts.
  bool _hasLoaded = false;
  bool get hasLoaded => _hasLoaded;

  List<int> idList = [];
  final expenseServices = ExpenseServices();

  List<Expense> expenseList = [];

  Future<void> initialLoading(BuildContext context, int id) async {
    isLoading = true;
    notifyListeners();

    try {
      idList = await expenseServices.gettingSplitExpense(id);

      /// One `search_read` for the whole set rather than a round trip per id.
      expenseList = idList.isEmpty
          ? []
          : await expenseServices.gettingGroupExpenses(
              domain: [
                ['id', 'in', idList],
              ],
            );
    } catch (e) {
      expenseList = [];
      showSnackBar(
        context,
        'Could not load the split expenses',
        backgroundColor: Colors.red,
      );
      // Not rethrown: the screen starts this and does not await it, so an
      // escaping error would surface as an unhandled async exception rather
      // than as the empty state the user should see.
    } finally {
      _hasLoaded = true;
      isLoading = false;
      notifyListeners();
    }
  }
}
