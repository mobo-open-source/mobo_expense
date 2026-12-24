import 'package:flutter/material.dart';
import 'package:mobo_expenses/features/company/providers/company_provider.dart';
import 'package:mobo_expenses/features/settings/providers/settings_provider.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/provider/user_provider.dart';
import 'package:provider/provider.dart';

import '../mocks/mock_provider.dart';

Widget wrapWithProviders({
  required Widget child,
  required ExpenseProvider expenseProvider,
  required CommonProvider commonProvider,
  required UserProvider userProvider,

  /// Screens read the selected company's name for their messages. Left out, a
  /// mock with no company selected stands in, so a test that does not care
  /// about the company does not have to provide one.
  CompanyProvider? companyProvider,
  SettingsProvider? settingsProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ExpenseProvider>.value(value: expenseProvider),
      ChangeNotifierProvider<CommonProvider>.value(value: commonProvider),
      ChangeNotifierProvider<UserProvider>.value(value: userProvider),
      ChangeNotifierProvider<CompanyProvider>.value(
        value: companyProvider ?? MockCompanyProvider(),
      ),
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settingsProvider ?? MockSettingsProvider(),
      ),
    ],
    child: MaterialApp(home: child),
  );
}
