import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../features/home/expense/expense_details_screen.dart';
import '../../model/expense_model.dart';
import '../../services/currency_symbol.dart';
import '../constants/constants.dart';
import 'status_badge.dart';

Widget expenseCardWidget(
  BuildContext context, {

  required String name,
  required String description,
  required String date,
  required String paidBy,
  required String status,
  required String amount,
  required Expense expense,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final Color statusColor = statusColorFor(status);
  final Color bgColor = statusColor.withValues(alpha: isDark ? 0.2 : 0.12);
  final Color textColor = statusColor;

  return GestureDetector(
    key: const Key('details_button'),
    onTap: () {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ExpenseDetailsScreen(
            key: Key('ExpenseDetails screens'),
            expense: expense,
            bgColor: bgColor,
            statusColor: textColor,
          ),
        ),
      );
    },
    child: Container(
      margin: EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.11) : Colors.white,
        borderRadius: BorderRadius.circular(MoboRadius.card),
        // Even and low rather than MoboShadows.soft's 6/6 offset, which
        // pooled under the bottom-right corner and read as a hard edge. A wide
        // blur with a small drop plus a faint contact layer lets the card melt
        // into the page.
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            spreadRadius: -2,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),

      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 14,
                        color: isDark ? Colors.white : MoboColor.redColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      date,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 5),
                  ],
                ),
              ),

              Expanded(
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        StatusBadge(
                          label: status.replaceAll('_', ' '),
                          color: statusColor,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    paidBy == "own_account"
                        ? "Paid By Self"
                        : "Paid By company",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),

              CompanyCurrency(
                builder: (context, symbol) => Text(
                  symbol.isEmpty ? amount : "$symbol $amount",
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
