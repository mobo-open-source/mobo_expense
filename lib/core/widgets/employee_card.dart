import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/model/employee.dart';
import '../constants/constants.dart';
import 'employee_avatar.dart';

Widget employeeCardWidget({
  required Employee employee,
  required bool istrailing,
  Widget? trailingIcon,
  VoidCallback? trailingFunction,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        /// Avatar
        EmployeeAvatar(employee: employee, radius: 22),

        const SizedBox(width: 14),

        /// Employee Info
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                employee.name,
                style: TextStyle(fontSize: 14),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                employee.workPhone ?? '—',
                style: MoboText.nav.copyWith(color: Colors.grey.shade700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),

        /// Trailing Icon
        if (istrailing)
          IconButton(
            key: Key("employee_remove"),
            onPressed: trailingFunction,
            icon:
                trailingIcon ??
                HugeIcon(
                  icon: HugeIcons.strokeRoundedCancelCircleHalfDot,
                  size: 24,
                  color: Colors.grey,
                ),
          ),
      ],
    ),
  );
}
