import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/home/expense/payment_slip.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mocktail/mocktail.dart';
import '../helpers/test_wrapper.dart';
import '../mocks/mock_provider.dart';

void main() {
  late MockExpenseProvider expenseProvider;
  late MockCommonProvider commonProvider;
  late MockUserProvider userProvider;
  setUp(() {
    expenseProvider = MockExpenseProvider();
    commonProvider = MockCommonProvider();
    userProvider = MockUserProvider();
    registerFallbackValue(FakeBuildContext());
    when(() => expenseProvider.isLoading).thenReturn(false);
    when(() => expenseProvider.isInitialLoading).thenReturn(false);
    when(() => expenseProvider.odooVersion).thenReturn('19');
    when(() => expenseProvider.loadedExpense).thenReturn([]);
    when(() => expenseProvider.expenses).thenReturn([]);
    when(() => expenseProvider.fkTogle).thenReturn(0);
    when(() => expenseProvider.canGoNext).thenReturn(false);
    when(() => expenseProvider.canGoPrevious).thenReturn(false);
    when(() => expenseProvider.paginationText).thenReturn('1–0 of 0');
    when(() => commonProvider.domain).thenReturn([]);
    when(() => commonProvider.selectedCategoryList).thenReturn({});
    when(() => userProvider.isAdmin).thenReturn(true);
    when(
      () => expenseProvider.gettingSearchedExpense(
        any(),
        admin: any(named: 'admin'),
        filter: any(named: 'filter'),
        reset: any(named: 'reset'),
      ),
    ).thenAnswer((_) async {});

    final fakeExpenses = [
      Expense(
        id: 1,
        name: 'Lunch',
        date: '2025-01-10',
        paymentMode: 'company',
        totalAmount: 150,
        state: 'paid',
        employeeId: [1, 'John'],
        splitExpense: [],
        activityIds: [],
        companyId: [1, 'My Company'],
        manager: [1, 'Manager'],
        attachment: [],
        department: [],
        description: "naas",
        productId: [],
        taxAmount: 22,
        taxIds: [],
        untaxAmount: 222,
      ),
    ];
    when(() => expenseProvider.loadedExpense).thenReturn(fakeExpenses);
    when(() => expenseProvider.expenses).thenReturn(fakeExpenses);
    when(() => expenseProvider.isLoading).thenReturn(false);
    when(() => expenseProvider.isInitialLoading).thenReturn(false);
    when(() => expenseProvider.odooVersion).thenReturn('19');
    when(() => expenseProvider.odooVersion).thenReturn('19');
  });

  testWidgets("payment slip loading", (WidgetTester tester) async {
    when(() => expenseProvider.invoiceLoading).thenReturn(true);
    when(
      () => expenseProvider.gettingInvoice(any(), any()),
    ).thenAnswer((_) async {});
    await tester.pumpWidget(
      wrapWithProviders(
        child: PaymentSlipPage(id: 1),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    await tester.pump();
    expect(find.byType(ShimmerBox), findsWidgets);
  });

  testWidgets("payment slip page  with no payment slip", (
    WidgetTester tester,
  ) async {
    when(() => expenseProvider.invoiceLoading).thenReturn(false);
    when(
      () => expenseProvider.gettingInvoice(any(), any()),
    ).thenAnswer((_) async {});

    await tester.pumpWidget(
      wrapWithProviders(
        child: PaymentSlipPage(id: 1),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    await tester.pump();
    expect(find.text("Payment Slip"), findsOneWidget);
    expect(find.text("No payment data found"), findsOneWidget);
  });

  testWidgets("show payment slip", (WidgetTester tester) async {
    when(() => expenseProvider.invoiceLoading).thenReturn(false);
    when(
      () => expenseProvider.gettingInvoice(any(), any()),
    ).thenAnswer((_) async {});
    when(() => expenseProvider.paySlip).thenReturn({"name": "sample"});

    await tester.pumpWidget(
      wrapWithProviders(
        child: PaymentSlipPage(id: 1),
        expenseProvider: expenseProvider,
        commonProvider: commonProvider,
        userProvider: userProvider,
      ),
    );
    await tester.pump();
    expect(find.text("sample"), findsOneWidget);
    expect(find.text("No payment data found"), findsNothing);
    expect(find.text("Download"), findsOneWidget);
  });
}
