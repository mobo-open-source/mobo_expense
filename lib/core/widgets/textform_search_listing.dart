import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../../shared/widgets/forms/mobo_field_shell.dart';
import '../../shared/widgets/pickers/mobo_date_picker.dart';

Widget textFormSearchListingWidget({
  Widget? icon,
  required String hintText,
  required bool isLeading,
  required bool isSearching,
  bool? date,
  Widget? trailingIcon,
  required bool readOnly,
  TextEditingController? controller,
  BuildContext? context,
  ValueChanged<String>? onSearchChanged,
  VoidCallback? trailingFunction,
  bool? isItNotes,
  required bool error,
  required bool isDark,
  bool? isBorder,
}) {
  return Container(
    width: double.infinity,
    constraints: (isItNotes ?? false)
        ? const BoxConstraints(minHeight: 50)
        : const BoxConstraints(minHeight: 50, maxHeight: 50),
    padding: const EdgeInsets.only(left: 16),
    decoration: BoxDecoration(
      color: isDark ? const Color(0xFF2C2C2C) : moboInputFill,
      borderRadius: BorderRadius.circular(12),
      border: (isBorder ?? false)
          ? Border.all(color: isDark ? moboDarkDivider : moboDivider, width: 1)
          : null,
    ),

    child: Row(
      children: [
        if (icon != null) ...[icon, const SizedBox(width: 12)],
        Expanded(
          child: TextFormField(
            controller: controller,
            readOnly: readOnly,
            cursorColor: AppTheme.primaryColor,
            style: GoogleFonts.manrope(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white : Colors.black,
            ),

            // Flutter only closes the keyboard on an outside tap on desktop;
            // on Android and iOS the field has to ask.
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            onChanged: (value) {
              if (!readOnly && isSearching && onSearchChanged != null) {
                onSearchChanged(value);
              }
            },
            onTap: () async {
              // Only a read-only date field opens the picker. The provider and
              // the context were read before this check, so tapping any other
              // field — a description, a manager, a company — threw on
              // `context!` for every caller that does not pass one.
              if (!readOnly || date != true) return;

              final fieldContext = context;
              if (fieldContext == null || controller == null) return;

              final now = DateTime.now();
              final current = controller.text.isEmpty
                  ? "${now.day}-${now.month}-${now.year}"
                  : controller.text;

              final value = await chooseDateTime(
                fieldContext,
                "select date",
                current,
              );
              // Null means the picker was dismissed, which leaves the date be.
              if (value == null) return;
              if (!fieldContext.mounted) return;

              fieldContext.read<CommonProvider>().changeDate(controller, value);
            },
            maxLines: isItNotes == null || isItNotes == false ? 1 : 3,

            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              hintText: hintText,
              hintStyle: GoogleFonts.manrope(
                fontSize: 14,
                fontStyle: FontStyle.italic,
                color: isDark ? Colors.grey[600] : Colors.grey[400],
              ),
            ),
          ),
        ),

        isLeading
            ? IconButton(onPressed: trailingFunction, icon: trailingIcon!)
            : SizedBox(),
      ],
    ),
  );
}

Future<String?> chooseDateTime(
  BuildContext context,
  String title,
  String expenseDate,
) async {
  /// Convert existing string → DateTime
  DateTime initialDate = DateFormat("dd-MM-yyyy").parse(expenseDate);

  final date = await showMoboDatePicker(
    context,
    initialDate: initialDate,
    firstDate: DateTime(2000),
    lastDate: DateTime(2050),
    helpText: "Select $title",
  );

  if (date == null) return null;

  String formatted = DateFormat("dd-MM-yyyy").format(date);
  return formatted;
}
