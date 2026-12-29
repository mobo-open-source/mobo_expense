import 'package:flutter/material.dart';
import '../../../../model/expense_model.dart';
import '../../../../services/currency_symbol.dart';

/// The totals pinned under an expense's details. Mirrors mobo Billing's
/// invoice totals section: a pale brand panel for Untaxed / Tax, then a solid
/// brand bar for the Total that also fills the bottom safe area.
class ExpenseBottomSheet extends StatelessWidget {
  final Expense expense;

  const ExpenseBottomSheet({super.key, required this.expense});

  static const Color _brand = Color(0xFFC03355);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: CurrencySymbol.forMany2one(expense.currencyId),
      builder: (context, snap) => CompanyCurrency(
        fallback: snap.data,
        builder: (context, symbol) => _sheet(context, symbol),
      ),
    );
  }

  Widget _sheet(BuildContext context, String symbol) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String fmt(num v) => symbol.isEmpty ? '$v' : '$symbol $v';

    return Container(
      width: double.infinity,
      color: isDark ? Colors.black : const Color(0xFFFAE6E8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Column(
              children: [
                _row('Untaxed Amount', fmt(expense.untaxAmount), isDark),
                const SizedBox(height: 8),
                _row('Tax', fmt(expense.taxAmount), isDark),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            color: _brand,
            child: SafeArea(
              top: false,
              left: false,
              right: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: _row(
                  'Total',
                  fmt(expense.totalAmount),
                  isDark,
                  isTotal: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, bool isDark, {bool isTotal = false}) {
    final style = TextStyle(
      fontSize: isTotal ? 16 : 15,
      fontWeight: isTotal ? FontWeight.bold : FontWeight.w400,
      color: isTotal ? Colors.white : (isDark ? Colors.white : Colors.black),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(value, style: style),
      ],
    );
  }
}
