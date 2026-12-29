import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobo_expenses/features/home/expense/helper/expense_search_catalog.dart';
import 'package:mobo_expenses/model/categories_full.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/model/montly_expense_model.dart';
import 'package:mobo_expenses/model/tax_model.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/services/common_service.dart';
import 'package:mobo_expenses/services/expense_services.dart';
import 'package:mobo_expenses/services/user_services.dart';
import 'package:provider/provider.dart';

import '../core/services/odoo_session_manager.dart';
import '../core/utils/amount.dart';

class CommonProvider extends ChangeNotifier {
  final CommonServices commonServices;
  CommonProvider({required this.commonServices});

  final discriptionController = TextEditingController();
  final employeeController = TextEditingController();
  final dateController = TextEditingController();
  final employee = TextEditingController();
  final categoryController = TextEditingController();
  final priceController = TextEditingController();
  final paidBy = TextEditingController();
  final manager = TextEditingController();
  final company = TextEditingController();
  final tax = TextEditingController();
  final note = TextEditingController();
  List<ExpenseCategory> categoryList = [];

  /// See [ExpenseProvider.hasLoadedExpenses] — same guard against the empty
  /// state rendering before the first fetch has finished.
  bool _hasLoadedCategories = false;
  bool get hasLoadedCategories => _hasLoadedCategories;

  bool _hasLoadedReports = false;

  /// Report screens guard on this rather than [isLoading]: the report batch is
  /// kicked off from a post-frame callback, so on the first frame `isLoading`
  /// is still false while every report list is empty — which rendered "No data
  /// found" for a moment before the skeleton appeared.
  bool get reportsLoading => isLoading || !_hasLoadedReports;

  /// Called once the report batch has finished, successfully or not.
  void markReportsLoaded() {
    if (_hasLoadedReports) return;
    _hasLoadedReports = true;
    notifyListeners();
  }

  ExpenseCategory? selectedCategory;
  bool isShow = false;
  bool categoryShow = false;
  bool isLoading = true;

  ///domain
  List<dynamic> domain = [];
  List<int> selectedIds = [];

  ///tax amount
  double taxAmount = 0.0;
  List<TaxModel> selectedTax = [];
  CategoriesFullModel? categoriesFullModel;
  bool categoriesLoading = false;

  List<dynamic> productCategory = [];

  List<MonthlyAmountModel> monthlyExpenseList = [];
  List<MonthlyAmountModel> paidExpenseList = [];
  List<dynamic> categoryReportList = [];
  List<dynamic> companyCategoryReportList = [];
  List<dynamic> companyDepartmentList = [];
  List<dynamic> employeesReportLis = [];
  List<MonthlyAmountModel> companyMonthlyExpense = [];

  @override
  void dispose() {
    // `tax` was disposed twice here, which throws "A TextEditingController was
    // used after being disposed" the moment this provider is torn down — on
    // logout, where the whole provider tree is rebuilt. `super.dispose()` also
    // ran first; ChangeNotifier's has to come last, after its members are
    // released.
    dateController.dispose();
    tax.dispose();
    paidBy.dispose();
    employeeController.dispose();
    note.dispose();
    company.dispose();
    super.dispose();
  }

  Set<ExpenseCategory> selectedCategoryList = {};

  final fromDateController = TextEditingController();
  final toDateController = TextEditingController();

  List<TaxModel> totalTax = [];

  List<TaxModel> totalTaxWithoutCompany = [];

  bool isFormReady({
    required String title,
    required String amount,
    required String date,
  }) {
    // Everything the form marks required, and in a state the server will
    // take: a description that isn't just spaces, and an amount that parses
    // and is above zero (`submitExpense` refuses anything else). "abc" or "0"
    // used to light the button up and then fail on tap.
    final parsedAmount = parseAmount(amount);

    return title.trim().isNotEmpty &&
        parsedAmount != null &&
        parsedAmount > 0 &&
        date.trim().isNotEmpty &&
        selctedEmployee != null &&
        selectedCategory != null;
  }

  final expenseService = ExpenseServices();
  final userServices = UserServices();

  Employee? selctedEmployee;
  Employee? filterEmployee;
  List<Employee> employeeList = [];

  ///++++++++++++++++++++Category ++++++++++++++

  getCategoryDetails(int categoryId) async {
    try {
      categoriesLoading = true;
      categoriesFullModel = null;

      final result = await commonServices.getSingleCategory(categoryId);
      categoriesFullModel = result;

      notifyListeners();
    } catch (e) {
    } finally {
      categoriesLoading = false;
      notifyListeners();
    }
  }

  ///++++++++ProductCategory++++++++

  bool productCategoryLoading = false;
  gettingProductCategory() async {
    try {
      isLoading = true;
      productCategory = [];

      final result = await commonServices.gettingTypedCategory();
      productCategory = result as List;
      notifyListeners();
    } catch (e) {
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///get filtered category

  // ---------------------------------------------------------------------
  // Search panel state — Odoo's own filters and group-by
  // ---------------------------------------------------------------------

  /// Odoo filter names (`hr_expense_view_search`) the user has ticked.
  Set<String> selectedFilterIds = {};

  /// The range's end is [toDateController], declared above. Odoo's "Expense
  /// Date" filter is a range, so the panel sends `>=` and `<=` rather than the
  /// single-day match the app used to.

  /// How many distinct things are narrowing the list, for the badge on the
  /// list screen: Odoo's filters plus each end of the date range.
  int get activeFilterCount =>
      selectedFilterIds.length +
      (fromDateController.text.trim().isEmpty ? 0 : 1) +
      (toDateController.text.trim().isEmpty ? 0 : 1);

  /// Drops the cached report aggregates.
  ///
  /// The report tabs fetch only when their list is empty, so emptying them is
  /// what makes the next visit re-read from the server. Called whenever an
  /// expense changes: every figure on those tabs is a `read_group` over
  /// expenses, and none of them was being refreshed after an edit.
  void invalidateReports() {
    monthlyExpenseList = [];
    paidExpenseList = [];
    categoryReportList = [];
    companyMonthlyExpense = [];
    companyCategoryReportList = [];
    companyDepartmentList = [];
    employeesReportLis = [];
    notifyListeners();
  }

  /// Ticks the filters Odoo would tick when the Expenses menu opens.
  ///
  /// Called once per account, on the list's first load, and only while the
  /// user has not chosen anything themselves — reapplying it after that would
  /// undo a deliberate "show me everyone's".
  void seedDefaultFilters({required int? odooMajor, required bool isAdmin}) {
    if (_defaultsSeeded) return;
    _defaultsSeeded = true;
    selectedFilterIds = ExpenseSearchCatalog.defaultFilterIds(
      odooMajor: odooMajor,
      isAdmin: isAdmin,
    ).toSet();
  }

  bool _defaultsSeeded = false;

  void toggleFilter(String id) {
    if (!selectedFilterIds.remove(id)) selectedFilterIds.add(id);
    notifyListeners();
  }

  void clearSearchPanel() {
    selectedFilterIds = {};
    fromDateController.text = '';
    toDateController.text = '';
    domain = [];
    // Deliberately left seeded: clearing means "show me everything", so the
    // default must not creep back on the next load.
    _defaultsSeeded = true;
    notifyListeners();
  }

  /// Builds the domain from everything the panel holds and loads the list.
  ///
  /// The composition itself lives in [ExpenseSearchCatalog], which follows
  /// Odoo's rule that filters in one separator group are OR-ed and the groups
  /// are AND-ed.
  ///
  /// [isAdmin] is the role, which decides which filters exist at all;
  /// [showAll] is the administrator's My/All toggle, which decides whether the
  /// query is scoped to the viewer's own expenses.
  Future<void> applyFilters(
    BuildContext context, {
    required int? odooMajor,
    required bool isApprover,
    required bool isAdmin,
    required bool showAll,
  }) async {
    // "My Expenses" and "My Team" are written against the logged-in user, so
    // the domain needs the uid; a session that cannot be read leaves it zero,
    // which simply matches nothing rather than matching everyone.
    final session = await OdooSessionManager.getCurrentSession();
    final uid = session?.userId ?? 0;

    domain = ExpenseSearchCatalog.buildDomain(
      selectedFilterIds: selectedFilterIds,
      uid: uid,
      odooMajor: odooMajor,
      isApprover: isApprover,
      isAdmin: isAdmin,
      dateFrom: _isoDate(fromDateController.text),
      dateTo: _isoDate(toDateController.text),
    );

    notifyListeners();

    // [showAll] — not the role — is what decides whether the query is scoped
    // to this user's own expenses: an administrator on the "My" toggle wants
    // their own list too, and a plain user can never pass anything else.
    final expenseProvider = context.read<ExpenseProvider>();
    if (expenseProvider.isGrouped) {
      await expenseProvider.loadGroups(filter: domain, admin: showAll);
    } else {
      await expenseProvider.loadExpenses(
        filter: domain,
        admin: showAll,
        reset: true,
      );
    }
  }

  /// `d-M-yyyy` as typed into the pickers, as the `yyyy-MM-dd` Odoo expects.
  static String? _isoDate(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    try {
      return DateFormat(
        'yyyy-MM-dd',
      ).format(DateFormat('d-M-yyyy').parse(text));
    } catch (_) {
      return null;
    }
  }

  getFilteredItems(
    Set<ExpenseCategory> filterCategory,
    String date,
    BuildContext? context, {
    int? id,
  }) async {
    try {
      selectedIds = filterCategory.map((c) => c.id).toList();

      final List<List<dynamic>> built = [];

      if (id != null && id != 0) {
        built.add(["employee_id", "=", id]);
      }

      if (date.isNotEmpty) {
        try {
          final parsed = DateFormat("d-M-yyyy").parse(date);
          final formatted = DateFormat("yyyy-MM-dd").format(parsed);
          built.add(["date", "=", formatted]);
        } catch (e) {}
      }

      if (selectedIds.isNotEmpty) {
        if (selectedIds.length == 1) {
          built.add(["product_id", "=", selectedIds.first]);
        } else {
          built.add(["product_id", "in", selectedIds]);
        }
      }
      domain = built;

      if (domain.isNotEmpty || context != null) {
        final expenseProvider = context!.read<ExpenseProvider>();
        await expenseProvider.loadExpenses(
          filter: domain.isEmpty ? const [] : domain,
          reset: true,
        );
      }

      notifyListeners();
    } catch (e) {}
  }

  changePaidBy(String changed) {
    paidBy.text = changed;
    notifyListeners();
  }

  ///fetch current expense of employee
  currentExpenseEmployee({bool selected = false, int id = 0}) async {
    try {
      isLoading = true;
      selctedEmployee = await userServices.gettingCurrentEmployee(
        selected: selected,
        id: id,
      );
      notifyListeners();
    } catch (e) {
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///initial

  initial(Expense expense) {
    discriptionController.text = expense.name;
    dateController.text = expense.date;

    // Odoo 20 lets a draft exist without a product (a receipt attached from
    // Odoo's own UI), in which case the user picks one rather than the edit
    // screen failing to open.
    // A product that is not in the loaded category list (archived, or not
    // expensable any more) is treated like none: `firstWhere` threw here and
    // the edit screen never opened.
    selectedCategory = expense.productId.isEmpty
        ? null
        : categoryList
              .where((cat) => cat.id == expense.productId[0])
              .firstOrNull;

    priceController.text = expense.totalAmount.toString();

    manager.text = expense.manager.length > 1 ? expense.manager[1] : '';

    paidBy.text = expense.paymentMode;

    company.text = expense.companyId.length > 1 ? expense.companyId[1] : '';
    note.text = expense.description.length > 1 ? expense.description : '';

    tax.text = expense.taxAmount.toString();
    isShow = false;
    categoryShow = false;

    notifyListeners();
  }

  ///typed employee List
  gettingTypedList(String value) async {
    try {
      isLoading = true;

      isShow = true;

      employeeList = await commonServices.getSearchEmployee(typed: value);

      notifyListeners();
    } catch (_) {
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///get employee list when type
  Future<List<Employee>> gettingTypedListEmployee(String value) async {
    try {
      return await commonServices.getSearchEmployee(typed: value);
    } catch (e) {
      return [];
    }
  }

  getSelectedCategory(ExpenseCategory? category) {
    selectedCategory = category;
    notifyListeners();
  }

  ///dispose tax

  disposeInTax() {
    selectedTax = [];
    selectedCategory = null;
    taxAmount = 0.0;
    isShow = false;
    paidBy.text = 'company_account';
    notifyListeners();
  }

  void addTax(TaxModel tax) {
    if (!selectedTax.contains(tax)) {
      selectedTax.add(tax);
      notifyListeners();
    }
  }

  void removeTax(TaxModel tax) {
    selectedTax.remove(tax);
    notifyListeners();
  }

  selectTax(List<TaxModel> tax) {
    selectedTax = tax;
    notifyListeners();
  }

  initialTax(List<dynamic> selectedTaxId) {
    // Taxes the company list doesn't hold (another company's, or archived)
    // are skipped: `firstWhere` threw on the first of them, which abandoned
    // the rest of the edit screen's setup with the taxes left empty.
    selectedTax = totalTax.where((t) => selectedTaxId.contains(t.id)).toList();
    notifyListeners();
  }

  bool gettingfulltaxloading = false;

  /// fetching all the tax
  getFullTaxWithoutCompany() async {
    try {
      isLoading = true;

      final taxes = await commonServices.gettingTaxByFullCompany();

      totalTaxWithoutCompany = taxes;
      notifyListeners();
    } catch (e) {
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///fetching tax by company
  getFullTax() async {
    try {
      isLoading = true;

      final taxes = await commonServices.gettingTaxByCompany();

      totalTax = taxes;
      notifyListeners();
    } catch (e) {
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///  fetch tax amount
  gettingTaxAmount(List<TaxModel> taxId, String amount) async {
    // Unparseable text ("abc", a lone "-") is an amount of zero, not an error
    // thrown into an unawaited call from a text field's onChanged.
    final amountInDouble = parseAmount(amount) ?? 0.0;

    try {
      taxAmount = 0.0;
      final result = await commonServices.calculateTax(taxId, amountInDouble);

      taxAmount = result;
      notifyListeners();
    } catch (e) {}
  }

  changeDate(TextEditingController controller, String date) {
    controller.text = date;
    notifyListeners();
  }

  removingEmployee() {
    selctedEmployee = null;

    isShow = true;
    notifyListeners();
  }

  changeToFalse() {
    isShow = false;
    notifyListeners();
  }

  changeToFalseCategory() {
    categoryShow = false;
    notifyListeners();
  }

  ///changing category
  changingCategory(bool change) {
    categoryShow = !change;
    notifyListeners();
  }

  ///changing
  changing(bool change) {
    isShow = !change;
    notifyListeners();
  }

  /// loading
  changingLoading(bool change) {
    isLoading = change;
    notifyListeners();
  }

  ///adding employee
  addEmployee(Employee initial) {
    selctedEmployee = initial;
    isShow = false;
    notifyListeners();
  }

  ///filter clear
  clearFilter() {
    domain = [];
    selectedCategoryList = {};
    fromDateController.text = '';
    notifyListeners();
  }

  ///togle
  void toggleSelection(ExpenseCategory c) {
    if (selectedCategoryList.contains(c)) {
      selectedCategoryList.remove(c);
      notifyListeners();
    } else {
      selectedCategoryList.add(c);
      notifyListeners();
    }
  }

  /// remove selected categoryList
  void removeSelected(ExpenseCategory c) {
    if (!selectedCategoryList.contains(c)) return;
    selectedCategoryList.remove(c);
  }

  ///report section

  getPaidExpenseReport() async {
    try {
      final client = await OdooSessionManager.getClient();

      final userId = client!.sessionId?.userId;

      paidExpenseList = [];
      final session = await OdooSessionManager.getCurrentSession();

      final groupDomain = [
        ['employee_id.user_id', '=', userId],
        [
          'state',
          'in',
          ExpenseSearchCatalog.paidStates(session?.odooMajorVersion),
        ],
        // Only expenses the employee paid out of pocket are reimbursed;
        // company-paid ones ("Company") must not count toward the total.
        ['payment_mode', '=', 'own_account'],
      ];
      final fields = ['total_amount'];
      // Grouped by month alone: `read_group` is lazy by default, so a second
      // groupby was never applied, and the report only ever plots the month.
      final groupBy = ['date:month'];

      final result = await commonServices.readGroupCommon(
        domain: groupDomain,
        fields: fields,
        groupBy: groupBy,
      );
      paidExpenseList = (result as List)
          .map((items) => MonthlyAmountModel.fromJson(items))
          .toList();

      notifyListeners();
    } catch (e) {}
  }

  ///get monthly report
  getMonthlyBasisReport() async {
    try {
      final client = await OdooSessionManager.getClient();

      final userId = client!.sessionId?.userId;

      monthlyExpenseList = [];

      final groupDomain = [
        ['employee_id.user_id', '=', userId],
      ];

      final fields = ['total_amount'];
      final groupBy = ['date:month'];

      final result = await commonServices.readGroupCommon(
        domain: groupDomain,
        fields: fields,
        groupBy: groupBy,
      );

      monthlyExpenseList = (result as List)
          .map((items) => MonthlyAmountModel.fromJson(items))
          .toList();

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  ///get company employees report
  getCompanyEmployees() async {
    try {
      employeesReportLis = [];
      final groupDomain = [];

      final fields = ['total_amount', 'employee_id'];
      final groupBy = ['employee_id'];

      final result = await commonServices.readGroupCommon(
        domain: groupDomain,
        fields: fields,
        groupBy: groupBy,
      );
      employeesReportLis = await _withEmployeeNames(result as List);

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  /// Gives every group row a proper `[id, name]` employee.
  ///
  /// The group key alone can come back as a bare number that is not reliably
  /// the employee's id, so the name is taken from the group's own expenses
  /// (via the row's `__domain`) — the same many2one the Expense list shows.
  /// Rows that resolve to the same employee are merged.
  Future<List> _withEmployeeNames(List rows) async {
    final merged = <String, Map<String, dynamic>>{};
    final order = <String>[];

    for (final r in rows) {
      final row = Map<String, dynamic>.from(r as Map);
      final v = row['employee_id'];
      List? employee = (v is List && v.length >= 2) ? v : null;

      if (employee == null && v != false && v != null) {
        try {
          final res = await OdooSessionManager.callKwWithCompany({
            'model': 'hr.expense',
            'method': 'search_read',
            'args': [row['__domain'] is List ? row['__domain'] : []],
            'kwargs': {
              'fields': ['employee_id'],
              'limit': 1,
            },
          });
          if (res is List && res.isNotEmpty) {
            final e = res.first['employee_id'];
            if (e is List && e.length >= 2) employee = e;
          }
        } catch (_) {}
      }

      employee ??= (v == false || v == null) ? null : [v, 'Employee $v'];
      row['employee_id'] = employee ?? false;

      final key = employee == null ? 'none' : '${employee[0]}';
      final existing = merged[key];
      if (existing == null) {
        merged[key] = row;
        order.add(key);
      } else {
        existing['total_amount'] =
            ((existing['total_amount'] as num?) ?? 0) +
            ((row['total_amount'] as num?) ?? 0);
      }
    }
    return [for (final k in order) merged[k]!];
  }

  ///  fetch company wise department report
  getCompanyWiseDepartment() async {
    try {
      companyDepartmentList = [];
      final groupDomain = [];

      final fields = ['total_amount'];
      final groupBy = ['department_id'];

      final result = await commonServices.readGroupCommon(
        domain: groupDomain,
        fields: fields,
        groupBy: groupBy,
      );
      companyDepartmentList = result as List;

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  /// fetch category report
  getCompanyWiseCategories() async {
    try {
      companyCategoryReportList = [];

      final groupDomain = [];

      final fields = ['total_amount'];
      final groupBy = ['product_id'];

      final result = await commonServices.readGroupCommon(
        domain: groupDomain,
        fields: fields,
        groupBy: groupBy,
      );
      companyCategoryReportList = result as List;

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  /// fetch monthly expense report
  getCompanyMonthlyExpense() async {
    try {
      companyMonthlyExpense = [];

      final groupDomain = [];

      final fields = ['total_amount'];
      // As above: the extra groupby was silently ignored by lazy read_group,
      // and the company report plots months.
      final groupBy = ['date:month'];
      final result = await commonServices.readGroupCommon(
        domain: groupDomain,
        fields: fields,
        groupBy: groupBy,
      );

      companyMonthlyExpense = (result as List)
          .map((items) => MonthlyAmountModel.fromJson(items))
          .toList();

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  ///fetch category report
  getCategoryReport() async {
    try {
      final client = await OdooSessionManager.getClient();

      final userId = client!.sessionId?.userId;
      categoryReportList = [];

      final groupDomain = [
        ['employee_id.user_id', '=', userId],
      ];

      final fields = ['total_amount'];
      final groupBy = ['product_id'];

      final result = await commonServices.readGroupCommon(
        domain: groupDomain,
        fields: fields,
        groupBy: groupBy,
      );
      categoryReportList = result as List;

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  ///pagination

  int currentPage = 1;
  final int pageSize = 20;
  int totalRecords = 0;

  int get startCount =>
      totalRecords == 0 ? 0 : ((currentPage - 1) * pageSize) + 1;

  int get endCount {
    final end = currentPage * pageSize;
    return end > totalRecords ? totalRecords : end;
  }

  String get paginationText =>
      totalRecords == 0 ? '0 of 0' : '$startCount–$endCount/$totalRecords';

  bool get canGoPrevious => currentPage > 1;
  bool get canGoNext => endCount < totalRecords;

  ///fetch all category by pagination

  Future<void> getAllCategory({bool reset = false}) async {
    try {
      isLoading = true;

      if (reset) {
        currentPage = 1;
        categoryList.clear();
      }

      notifyListeners();

      final offset = (currentPage - 1) * pageSize;

      final res = await commonServices.getTotalCategory(
        offset: offset,
        limit: pageSize,
      );

      categoryList = res ?? [];

      totalRecords = await commonServices.getCategoryCount();
    } catch (e) {
    } finally {
      _hasLoadedCategories = true;
      isLoading = false;
      notifyListeners();
    }
  }

  void nextPage() {
    if (!canGoNext) return;
    currentPage++;
    getAllCategory();
  }

  void previousPage() {
    if (!canGoPrevious) return;
    currentPage--;
    getAllCategory();
  }

  /// reset method

  void reset() {
    /// Clear controllers
    discriptionController.clear();
    employeeController.clear();
    dateController.clear();
    employee.clear();
    categoryController.clear();
    priceController.clear();
    paidBy.clear();
    manager.clear();
    company.clear();
    tax.clear();
    note.clear();
    fromDateController.clear();
    toDateController.clear();

    /// Clear selections & flags
    selectedCategory = null;
    selctedEmployee = null;
    selectedCategoryList.clear();
    selectedTax.clear();
    totalTax.clear();

    taxAmount = 0.0;
    isShow = false;
    categoryShow = false;
    isLoading = false;
    categoriesLoading = false;
    productCategoryLoading = false;
    gettingfulltaxloading = false;

    /// Clear lists
    categoryList.clear();
    productCategory.clear();
    employeeList.clear();
    monthlyExpenseList.clear();
    paidExpenseList.clear();
    categoryReportList.clear();
    companyCategoryReportList.clear();
    companyDepartmentList.clear();
    employeesReportLis.clear();
    companyMonthlyExpense.clear();

    /// Clear filters
    domain.clear();
    selectedIds.clear();
    // Odoo's own filters go too: they are the ones the search panel shows as
    // ticked, and leaving them behind meant a new account opened the panel
    // with the previous account's selection already applied.
    selectedFilterIds = {};

    /// Pagination reset
    currentPage = 1;
    totalRecords = 0;

    notifyListeners();
  }

  ///update category
  Future<bool> updateCategory({required int id, required dynamic data}) async {
    try {
      if (data == null) {
        return false;
      }
      await commonServices.updateCategory(data, id);

      return true;
    } catch (e) {
      return false;
    }
  }

  ///submit category

  Future<bool> submitCategory({
    required dynamic data,
    required String name,
  }) async {
    try {
      if (name.isEmpty) {
        return false;
      }
      await commonServices.addingCategory(data);
      return true;
    } catch (e) {
      return false;
    }
  }
}
