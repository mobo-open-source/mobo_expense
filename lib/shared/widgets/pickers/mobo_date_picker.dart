import 'package:flutter/material.dart';

import '../../../core/constants/constants.dart';

/// The one branded date picker for the whole app.
///
/// Every date field used to call the raw `showDatePicker` directly, each with
/// its own copy of the theming override — and both copies hardcoded
/// `ColorScheme.light(...)`, so opening a date field while the app was in
/// dark mode popped up a plain white calendar over a dark screen. One of the
/// two copies also never set a `datePickerTheme` at all, so its calendar's
/// header and corner radius were Flutter's stock ones rather than this app's,
/// meaning the two existing date pickers didn't even look like each other.
///
/// This picks the branded primary colour in both themes, and switches the
/// surface/text colours to match whichever theme is actually active.
Future<DateTime?> showMoboDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
  String? helpText,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  const primary = MoboColor.redColor;
  final surface = isDark ? const Color(0xFF303030) : Colors.white;

  return showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate ?? DateTime(2000),
    lastDate: lastDate ?? DateTime(2100),
    helpText: helpText,
    builder: (context, child) {
      final base = Theme.of(context);
      return Theme(
        data: base.copyWith(
          colorScheme: base.colorScheme.copyWith(
            primary: primary,
            onPrimary: Colors.white,
            surface: surface,
            onSurface: isDark ? Colors.white : Colors.black,
          ),
          dialogTheme: DialogThemeData(backgroundColor: surface),
          datePickerTheme: DatePickerThemeData(
            backgroundColor: surface,
            headerBackgroundColor: primary,
            headerForegroundColor: Colors.white,
            dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) return primary;
              return Colors.transparent;
            }),
            dayForegroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) return Colors.white;
              return isDark ? Colors.white : Colors.black;
            }),
            todayBorder: const BorderSide(color: primary, width: 1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(foregroundColor: primary),
          ),
        ),
        child: child!,
      );
    },
  );
}
