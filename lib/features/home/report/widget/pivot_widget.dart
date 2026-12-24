import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/constants.dart';
import '../../../../model/montly_expense_model.dart';
import '../../../../services/currency_symbol.dart';

class PivotWidget extends StatelessWidget {
  final List<MonthlyAmountModel> data;

  const PivotWidget({super.key, required this.data});

  static const double leftWidth = 150;
  static const double colWidth = 150;
  static const double rowHeight = 60;

  List<String> get months => data.map((e) => e.month).toList();

  double get grandTotal => data.fold(0, (sum, e) => sum + e.amount);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // The same card recipe every other section of a report screen already
    // uses (see `simpleCardWidget`) — a themed surface, rounded corners and a
    // soft shadow. The table used to sit on a bare, undecorated `Container`
    // (its `BoxDecoration` set only `borderRadius`, which does nothing
    // without a fill or border to round), so Pivot was the one view on these
    // screens with no card around it at all.
    //
    // No height cap here: the card grows with its rows and the page's own
    // ListView scrolls it. Capping this card's height meant nesting a
    // vertical scroller inside the page's vertical ListView, and same-axis
    // nested scrollables fight over the drag gesture — the page had to
    // disable its own scrolling to let the table win, which broke scrolling
    // for the rest of the page. Only the horizontal scroller below is nested
    // here, and it's a different axis from the page's ListView, so there's
    // no conflict.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey.withOpacity(0.11) : Colors.white,
        borderRadius: BorderRadius.circular(MoboRadius.card),
        boxShadow: [MoboShadows.soft],
      ),
      child: Consumer<CommonProvider>(
        builder: (context, commonProvider, child) {
          /// ---------------- LOADING ----------------
          if (commonProvider.reportsLoading) {
            return _buildLoadingTable(isDark);
          }

          /// ---------------- EMPTY ----------------
          if (data.isEmpty) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HugeIcon(
                  icon: HugeIcons.strokeRoundedFileRemove,
                  size: 60,
                  color: isDark ? Colors.grey[500] : Colors.grey[400],
                ),
                const SizedBox(height: 8),
                Text(
                  "No data found",
                  style: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ],
            );
          }

          /// ---------------- TABLE ----------------
          return CompanyCurrency(
            builder: (context, symbol) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              // The Sales app's order-lines table: a 6dp rounded box with a
              // soft shadow, a 1dp outline, and rules between rows only —
              // no vertical grid lines.
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF2D2D2D) : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Colors.black26
                          : Colors.grey.withOpacity(0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: _rule(isDark), width: 1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Table(
                    defaultColumnWidth: const FixedColumnWidth(colWidth),
                    columnWidths: const {0: FixedColumnWidth(leftWidth)},
                    border: TableBorder(
                      horizontalInside: BorderSide(
                        color: _rule(isDark),
                        width: 1,
                      ),
                    ),
                    children: [
                      _buildHeaderRow(isDark),
                      _buildTotalRow(isDark, symbol),
                      ..._buildMonthRows(isDark, symbol),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static Color _rule(bool isDark) =>
      isDark ? Colors.grey[700]! : Colors.grey[300]!;

  /// ---------------- LOADING SKELETON ----------------

  /// Mirrors the pivot table: a bordered grid with a header row, a total row
  /// and month rows, using the same row height and column widths.
  Widget _buildLoadingTable(bool isDark) {
    const cols = 4;
    Widget cell(double w, double h) => SizedBox(
      width: colWidth,
      height: rowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ShimmerLine(width: w, height: h),
        ),
      ),
    );

    TableRow row(double w, double h, {Color? fill}) => TableRow(
      decoration: fill == null ? null : BoxDecoration(color: fill),
      children: List.generate(cols, (_) => cell(w, h)),
    );

    return AppShimmer(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        child: Table(
          defaultColumnWidth: const FixedColumnWidth(colWidth),
          border: TableBorder(
            horizontalInside: BorderSide(color: _rule(isDark), width: 1),
          ),
          children: [
            row(
              70,
              12,
              fill: isDark ? const Color(0xFF3A3A3A) : const Color(0xFFF8F9FA),
            ),
            row(80, 12),
            for (var i = 0; i < 5; i++) row(i.isEven ? 90 : 64, 12),
          ],
        ),
      ),
    );
  }

  static String _money(String symbol) => symbol.isEmpty ? '' : '$symbol ';

  /// ---------------- HEADER ROW ----------------

  TableRow _buildHeaderRow(bool isDark) {
    return TableRow(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF3A3A3A) : const Color(0xFFF8F9FA),
      ),
      children: [
        _headerCell("Total", leftWidth, isDark),
        ...months.map((m) => _headerCell(m, colWidth, isDark)),
        _headerCell("Total In Currency", colWidth, isDark),
      ],
    );
  }

  /// ---------------- TOTAL ROW ----------------

  TableRow _buildTotalRow(bool isDark, String symbol) {
    return TableRow(
      children: [
        _cell(isDark, "Total", leftWidth, isBold: true),
        ...data.map(
          (e) => _cell(
            isDark,
            "${_money(symbol)}${e.amount.toStringAsFixed(2)}",
            colWidth,
          ),
        ),
        _cell(
          isDark,
          "${_money(symbol)}${grandTotal.toStringAsFixed(2)}",
          colWidth,
          isBold: true,
        ),
      ],
    );
  }

  /// ---------------- MONTH ROWS ----------------

  List<TableRow> _buildMonthRows(bool isDark, String symbol) {
    return months.map((currentMonth) {
      final amount = data.firstWhere((e) => e.month == currentMonth).amount;

      return TableRow(
        children: [
          _cell(isDark, currentMonth, leftWidth),
          ...months.map(
            (m) => m == currentMonth
                ? _cell(
                    isDark,
                    "${_money(symbol)}${amount.toStringAsFixed(2)}",
                    colWidth,
                  )
                : _cell(isDark, "", colWidth),
          ),
          _cell(
            isDark,
            "${_money(symbol)}${amount.toStringAsFixed(2)}",
            colWidth,
            isBold: true,
          ),
        ],
      );
    }).toList();
  }

  /// ---------------- CELL WIDGETS ----------------

  Widget _cell(bool isDark, String text, double width, {bool isBold = false}) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: isBold ? FontWeight.w600 : FontWeight.w500,
          color: isDark ? Colors.grey[300] : Colors.grey[700],
          height: 1.3,
        ),
      ),
    );
  }

  Widget _headerCell(String text, double width, bool isDark) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : Colors.grey[800],
        ),
      ),
    );
  }
}
