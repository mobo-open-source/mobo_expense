import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/model/company_expense_model.dart';
import 'package:mobo_expenses/model/department_model.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/services/expense_services.dart';
import 'package:mobo_expenses/services/user_services.dart';
import 'package:mocktail/mocktail.dart';

class _Services extends Mock implements ExpenseServices {}

class _Users extends Mock implements UserServices {}

class _Context extends Fake implements BuildContext {}

Expense _own(double amount) => Expense.fromJson({
  'id': 1,
  'name': 'x',
  'state': 'draft',
  'total_amount': amount,
});

CompanyExpenseModel _company(double amount) => CompanyExpenseModel(
  id: 1,
  employeeId: 7,
  totalAmount: amount,
  departmentId: 3,
  departmentName: 'Sales',
  companyId: 1,
  companyName: 'Co',
  state: 'submitted',
);

void main() {
  late _Services services;
  late ExpenseProvider provider;
  final context = _Context();

  setUp(() {
    services = _Services();
    final users = _Users();
    when(
      () => users.getDepartmentList(),
    ).thenAnswer((_) async => [Department(id: 3, name: 'Sales')]);
    when(
      () => services.getTotalCompany(),
    ).thenAnswer((_) async => [_company(50)]);
    provider = ExpenseProvider(services: services, userService: users);
  });

  void ownAre(Future<List<Expense>> Function() answer) =>
      when(() => services.gettingExpense()).thenAnswer((_) => answer());

  void expectCompanyOnce() {
    expect(provider.totalCompanyExpense, 50);
    expect(provider.pendingApprovalNo, 1);
    expect(provider.departmentExpense.single.expense, 50);
  }

  test('company figures load for an admin with no expenses', () async {
    ownAre(() async => []);

    await provider.getExpenses(context, true);

    expectCompanyOnce();
    expect(provider.isLoading, isFalse);
  });

  test('overlapping loads do not add up', () async {
    ownAre(() async => [_own(10)]);

    await Future.wait<dynamic>([
      provider.getExpenses(context, true),
      provider.getExpenses(context, true),
    ]);

    expect(provider.totalExpenses, 10);
    expect(provider.totalNoDraft, 1);
    expectCompanyOnce();
  });

  test('an older load that finishes last is ignored', () async {
    final first = Completer<List<Expense>>();
    ownAre(() => first.future);
    final older = provider.getExpenses(context, true);

    ownAre(() async => [_own(20)]);
    await provider.getExpenses(context, true);
    first.complete([_own(999)]);
    await older;

    expect(provider.totalExpenses, 20);
    expectCompanyOnce();
  });

  test('a load started before reset does not come back', () async {
    final pending = Completer<List<Expense>>();
    ownAre(() => pending.future);
    final load = provider.getExpenses(context, true);

    provider.reset();
    pending.complete([_own(10)]);
    await load;

    expect(provider.totalExpenses, 0);
    expect(provider.totalCompanyExpense, 0);
    expect(provider.isLoading, isFalse);
  });

  test('company figures are cleared for a non-admin', () async {
    ownAre(() async => [_own(10)]);
    await provider.getExpenses(context, true);

    await provider.getExpenses(context, false);

    expect(provider.totalCompanyExpense, 0);
    expect(provider.departmentExpense, isEmpty);
  });
}
