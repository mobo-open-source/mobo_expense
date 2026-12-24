import 'package:flutter/material.dart';
import 'package:mobo_expenses/core/services/session_service.dart';
import 'package:mobo_expenses/features/company/providers/company_provider.dart';
import 'package:mobo_expenses/features/profile/providers/profile_provider.dart';
import 'package:mobo_expenses/features/settings/providers/settings_provider.dart';
import 'package:mobo_expenses/provider/bottom_nav_provider.dart';
import 'package:mobo_expenses/services/expense_services.dart';
import 'package:mocktail/mocktail.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/provider/user_provider.dart';

class MockExpenseProvider extends Mock implements ExpenseProvider {
  /// The "first load has finished" guards default to true so tests that only
  /// stub `isLoading` keep exercising the state they mean to. The screens read
  /// `isLoading || !hasLoadedX`, so stubbing `isLoading` still drives the
  /// skeleton on and off exactly as before these guards existed.
  @override
  bool get hasLoadedExpenses => true;

  @override
  bool get hasLoadedApprovals => true;

  /// Grouping is off unless a test says otherwise, so every screen test keeps
  /// exercising the flat list without having to know the grouped list exists.
  @override
  bool get isGrouped => false;

  @override
  bool get hasLoadedPaySlip => true;

  /// The split wizard's original amount. Zero pairs with the empty
  /// `splitExpenseList` most tests stub, which leaves the dialog balanced.
  @override
  double get splitOriginalAmount => 0;

  /// The pagination bars read these counts while building; an unstubbed mock
  /// answers null, which is not an int. Zero is an empty list.
  @override
  int get totalRecords => 0;

  @override
  int get totalRecordsApproval => 0;

  @override
  int get pageSize => 20;

  @override
  int get pageSizeApproval => 20;
}

class MockCommonProvider extends Mock implements CommonProvider {
  @override
  bool get hasLoadedCategories => true;

  /// No Odoo filter is ticked unless a test says so.
  @override
  Set<String> selectedFilterIds = {};

  /// Nothing is filtering the list unless a test sets it up, so the badge on
  /// the list header reads zero rather than throwing on an unstubbed getter.
  @override
  int get activeFilterCount => 0;

  /// The category list's pagination bar reads the total and page size while
  /// building.
  @override
  int get totalRecords => 0;

  @override
  int get pageSize => 20;

  /// The filter sheet's date-range end. Real controllers rather than stubs,
  /// because the sheet reads their text while building.
  @override
  final TextEditingController toDateController = TextEditingController();

  /// Mirrors the real getter minus the first-load guard, so a stubbed
  /// `isLoading` still decides whether report screens show their skeleton.
  @override
  bool get reportsLoading => isLoading;
}

class MockProfileProvider extends Mock implements ProfileProvider {
  /// The contact fields are assumed present unless a test says otherwise, so
  /// the profile screen renders them without every test having to stub the
  /// capability probe.
  @override
  bool get hasPhoneField => true;

  @override
  bool get hasMobileField => true;

  /// Every profile row is offered unless a test says otherwise; the screen asks
  /// this for each row it draws, and an unstubbed mock answers null.
  @override
  bool isProfileFieldAvailable(String field) => true;
}

class MockSettingsProvider extends Mock implements SettingsProvider {}

class MockBottomProvider extends Mock implements BottomNavProvider {}

class MockCompanyProvider extends Mock implements CompanyProvider {}

class MockUserProvider extends Mock implements UserProvider {}

class FakeBuildContext extends Fake implements BuildContext {}

class MockSessionService extends Mock implements SessionService {}
