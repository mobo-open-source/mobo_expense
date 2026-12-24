import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mime/mime.dart';
import 'package:mobo_expenses/model/department_expense.dart';
import 'package:mobo_expenses/model/expense_attachment_model.dart';
import 'package:mobo_expenses/model/expense_group.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/model/invoice_model.dart';
import 'package:mobo_expenses/model/journal_model.dart';
import 'package:mobo_expenses/model/split_list_model.dart';
import 'package:mobo_expenses/model/user_model.dart';
import 'package:mobo_expenses/provider/user_provider.dart';
import 'package:mobo_expenses/services/expense_services.dart';
import 'package:mobo_expenses/services/invoice_services.dart';
import 'package:mobo_expenses/services/user_services.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:provider/provider.dart';
import '../core/exceptions/error_mapper.dart';
import '../core/services/odoo_session_manager.dart';
import '../core/utils/odoo_version.dart';
import '../core/utils/custom_snackbar.dart';
import '../core/utils/snackbar.dart';
import '../features/home/home_screen.dart';
import '../model/account_move_line_model.dart';
import '../model/company_expense_model.dart';
import '../model/department_model.dart';
import '../features/home/expense/helper/expense_refresh.dart';

class ExpenseProvider extends ChangeNotifier {
  final ExpenseServices services;

  ExpenseProvider({required this.services});

  bool _initialLoaded = false;
  bool _isInitialLoading = true;

  bool get isInitialLoading => _isInitialLoading;

  void setInitialLoading(bool v) {
    if (_initialLoaded) return;
    _isInitialLoading = v;
    notifyListeners();
  }

  void markInitialLoaded() {
    _initialLoaded = true;
  }

  List<Expense> expenses = [];
  bool isLoading = false;

  /// False until a list fetch has actually finished.
  ///
  /// `isLoading` starts false and is only raised once a screen's post-frame
  /// callback runs, so the very first frame would otherwise see an empty list
  /// with nothing loading — and flash the "no results" state before the
  /// skeleton ever appeared. Screens show their skeleton while
  /// `isLoading || !hasLoadedExpenses`.
  /// Why the last expense-list load failed, in words for the user — null when
  /// it succeeded. Without it a failed load (no network, server down) leaves an
  /// empty list that reads as "no expenses" or "nothing matches the filter".
  String? listLoadError;

  /// The same for the approvals list.
  String? approvalLoadError;

  bool _hasLoadedExpenses = false;
  bool get hasLoadedExpenses => _hasLoadedExpenses;

  bool _hasLoadedApprovals = false;
  bool get hasLoadedApprovals => _hasLoadedApprovals;
  double totalAmountToSubmit = 0.0;
  double totalAmountWaiting = 0.0;
  int totalNoDraft = 0;
  int totalNoSubmitted = 0;
  int totalNoRefused = 0;
  int totalApproved = 0;
  int totalApprovedMy = 0;
  int totalPosted = 0;
  int totalNoPaid = 0;
  int pendingApprovalNo = 0;
  double waitingReimbursement = 0.0;
  double totalExpenses = 0;
  double totalCompanyExpense = 0.0;
  int totalCompanyRefused = 0;
  List<CompanyExpenseModel> companyExpense = [];
  List<Department> departmentList = [];
  List<DepartmentExpens> departmentExpense = [];
  int fkTogle = 0;
  ExpenseAttachmentModel? attachment;
  int? attachmentId;
  bool isAttachmentChanged = false;
  bool isServerLoading = false;
  bool isDeleted = false;
  Invoice? invoice;
  bool invoiceLoading = false;

  /// False until [gettingInvoice] has run to completion, success or failure.
  /// Guards the payment slip's empty state the same way [hasLoadedExpenses]
  /// guards the expense list. Deliberately not inferred from `paySlip == null`,
  /// because a failed fetch also leaves it null and must show "no data" rather
  /// than a skeleton that never resolves.
  bool _hasLoadedPaySlip = false;
  bool get hasLoadedPaySlip => _hasLoadedPaySlip;
  AccountMoveLine? moveLine;
  bool popUpLoading = false;
  String odooVersion = '';

  List<Expense> approvalExpense = [];

  /// fetching odoo version
  ///
  /// Kept as the bare major ("19"), so every screen reading [odooVersion]
  /// compares the same thing no matter which login path saved the session.
  getOdooVersion() async {
    final session = await OdooSessionManager.getCurrentSession();
    odooVersion = OdooVersion.normalize(
      session?.version ?? session?.odooSession.serverVersion,
    );
    notifyListeners();
  }

  /// The server's major Odoo version, or null when it is not known yet.
  int? get odooMajorVersion => OdooVersion.majorOf(odooVersion);

  /// True when the connected server is Odoo [major] or newer.
  bool isOdooAtLeast(int major) => OdooVersion.isAtLeast(odooVersion, major);

  List<JournalModel> totalJournal = [];
  JournalModel? selectedJournal;

  bool errorJournal = false;
  List<SplitExpense> splitExpenseList = [];
  int wizardId = 0;
  bool isEditable = false;

  dynamic paySlip;

  ///addExpenseInitial
  expenseInitial() {
    resetAttachmentState();

    notifyListeners();
  }

  /// Forgets any receipt left over from a previous form, without notifying.
  ///
  /// The attachment, its id and the "changed" / "deleted" flags all live on
  /// this shared provider, so a file picked on one form and abandoned stayed
  /// picked — and `attachmentId` stayed pointing at the *previous* expense's
  /// attachment, which the next form's delete would then remove. Silent so a
  /// screen can call it from `initState`, before its first build.
  void resetAttachmentState() {
    attachment = null;
    attachmentId = null;
    isAttachmentChanged = false;
    isDeleted = false;
  }

  initialExpense() {
    loadedExpense = [];
  }

  final journalDateController = TextEditingController();
  final refuseReasonController = TextEditingController();
  final userService = UserServices();
  final invoiceService = InvoiceServices();

  changeEditable(bool value) {
    isEditable = value;
    notifyListeners();
  }

  changeErrorJournal(bool change) {
    errorJournal = change;
    notifyListeners();
  }

  /// Preselects the journal and today's date for the posting dialog.
  ///
  /// Returns false when the company has no purchase journal, which the caller
  /// reports rather than pressing on — this used to index straight into an
  /// empty list and rely on the resulting RangeError being caught somewhere up
  /// the stack.
  Future<bool> initialJournal() async {
    if (totalJournal.isEmpty) {
      selectedJournal = null;
      notifyListeners();
      return false;
    }

    /// Matches Odoo's own default: the company's configured expense journal,
    /// then the first purchase journal.
    final configuredId = await services.gettingCompanyExpenseJournalId();
    selectedJournal = totalJournal.firstWhere(
      (journal) => journal.id == configuredId,
      orElse: () => totalJournal.first,
    );

    journalDateController.text =
        "${DateTime.now().day}-${DateTime.now().month}-${DateTime.now().year}";
    notifyListeners();
    return true;
  }

  clearRefuseReason() {
    refuseReasonController.text = '';
    notifyListeners();
  }

  /// Amount the split has to add back up to, from the wizard itself.
  double splitOriginalAmount = 0;

  /// Opens Odoo's split wizard and keeps its lines for the dialog.
  ///
  /// Errors are raised: Odoo 19 refuses to open the wizard for a posted or
  /// non-editable expense with a UserError whose message is the only thing
  /// telling the user why, and swallowing it left the dialog opening empty.
  Future<void> splitExpense(int expenseId) async {
    for (final line in splitExpenseList) {
      line.dispose();
    }
    splitExpenseList = [];

    final session = await services.splitExpense(expenseId);
    splitExpenseList = session.lines;
    wizardId = session.wizardId;
    splitOriginalAmount = session.originalAmount;
    notifyListeners();
  }

  /// Adds a line to the open wizard, seeded from the first existing one.
  Future<void> addSplitLine() async {
    if (splitExpenseList.isEmpty) return;
    final line = await services.addSplitLine(
      wizardId: wizardId,
      template: splitExpenseList.first,
    );
    splitExpenseList = [...splitExpenseList, line];
    notifyListeners();
  }

  /// Removes a line from the open wizard. The last line is never removed —
  /// the wizard writes its first line back onto the original expense.
  Future<void> removeSplitLine(SplitExpense line) async {
    if (splitExpenseList.length <= 1) return;
    await services.removeSplitLine(line.id);
    splitExpenseList = splitExpenseList.where((e) => e.id != line.id).toList();
    line.dispose();
    notifyListeners();
  }

  changeLoading(bool val) {
    isLoading = val;
    notifyListeners();
  }

  /// Which list load is the newest. Each [gettingSearchedExpense] and
  /// [loadExpenses] takes the next number and, after every await, gives way if
  /// a newer one has started — so typing while a search is still loading, or
  /// clearing the box, is answered by the last thing asked for, never by a slow
  /// earlier response landing on top of it.
  int _listLoadGeneration = 0;

  ///gettingSearchExpense

  gettingSearchedExpense(
    String searchText, {
    bool reset = false,
    bool admin = false,
    List<dynamic> filter = const [],
  }) async {
    final generation = ++_listLoadGeneration;
    bool isCurrent() => generation == _listLoadGeneration;

    try {
      isLoading = true;
      listLoadError = null;

      if (reset) currentPage = 1;

      isLoading = true;
      notifyListeners();

      final offset = (currentPage - 1) * pageSize;

      final res = await services.gettingExpensePagination(
        filter: filter,

        limit: pageSize,
        offset: offset,
        search: searchText,
        isAdmin: admin,
      );
      if (!isCurrent()) return;

      /// The expenses screen renders `loadedExpense`, so search results have to
      /// land there too — writing only to `expenses` left the list showing the
      /// previous unsearched page. `expenses` is kept in step for the dashboard
      /// and the filter helpers that read it.
      final count = await services.getExpenseCount(
        search: searchText,
        isAdmin: admin,
        filter: filter,
      );
      if (!isCurrent()) return;

      expenses = res;
      loadedExpense = res;
      totalRecords = count;

      notifyListeners();
    } catch (e) {
      // A search that failed must not look like one that found nothing.
      if (isCurrent()) {
        listLoadError = ErrorMapper.toAppException(e).message;
        expenses = [];
        loadedExpense = [];
        totalRecords = 0;
      }
    } finally {
      // A superseded search leaves the loading state to the one that
      // replaced it, which is still running.
      if (isCurrent()) {
        _hasLoadedExpenses = true;
        isLoading = false;
        notifyListeners();
      }
    }
  }

  ///fetching purchase journal

  Future<void> gettingPurchaseJournal() async {
    // Raised, not swallowed: the posting dialog cannot do anything useful
    // without journals, and hiding the reason left it showing an unrelated
    // error instead of the server's.
    totalJournal = await services.gettingPurchaseJournal();
    notifyListeners();
  }

  deleteAttachment() {
    attachment = null;
    isDeleted = true;

    notifyListeners();
  }

  /// Downloads the invoice PDF and returns its bytes for the caller to save.
  ///
  /// Raised, not swallowed: an empty catch here returned null to a caller that
  /// went straight on to open it, so a failed download was indistinguishable
  /// from a dead button.
  Future<Uint8List> downloadInvoice(int moveId) async {
    try {
      popUpLoading = true;
      notifyListeners();

      return await invoiceService.downloadInvoice(moveId);
    } finally {
      popUpLoading = false;
      notifyListeners();
    }
  }

  ///fetch invoice

  Future<void> gettingInvoice(int id, BuildContext context) async {
    try {
      invoiceLoading = true;
      _hasLoadedPaySlip = false;
      invoice = null;
      moveLine = null;
      notifyListeners();

      /// Get invoice / payment data
      final response = await invoiceService.getInvoice(id);

      if (response == null || response.isEmpty) {
        throw Exception("No invoice data found");
      }

      if (response[0]["partner_id"] == false) {
        paySlip = response[0];
        notifyListeners();

        return;
      }

      invoice = Invoice.fromJson(response.first);

      if (invoice!.invoiceLineIds.isEmpty) {
        throw Exception("Invoice has no lines");
      }

      final lineId = invoice!.invoiceLineIds.first;

      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'account.move.line',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', lineId],
          ],
          'fields': ['id', 'quantity', 'price_unit', 'name', 'price_subtotal'],
        },
      });

      if (res != null && res.isNotEmpty) {
        moveLine = AccountMoveLine.fromJson(res.first);
      }

      notifyListeners();
    } on OdooException catch (e) {
      final msg = e.toString().split("message:").last.split(",").first.trim();

      showSnackBar(context, msg, backgroundColor: Colors.red);
    } finally {
      _hasLoadedPaySlip = true;
      invoiceLoading = false;
      notifyListeners();
    }
  }

  ///deleting expense

  Future<bool> deleteExpense(int expenseId) async {
    try {
      final response = await services.deleteItems(expenseId, 'hr.expense');

      return response;
    } on OdooException catch (e) {
      rethrow;
    }
  }

  ///update expesnes

  Future<bool> updateExpense(
    Expense expense, {
    ExpenseAttachmentModel? gettingAttachment,
  }) async {
    try {
      isServerLoading = true;
      notifyListeners();

      final newReceipt = gettingAttachment ?? attachment;

      if (isAttachmentChanged && newReceipt != null) {
        // Writing the expense is part of the attachment call: it updates the
        // record and then creates, or overwrites, the receipt.
        if (expense.attachment.isEmpty) {
          await services.updateAttachment(newReceipt, expense);
        } else {
          await services.updateAttachment(
            newReceipt,
            expense,
            attachmentId: expense.attachment[0],
          );
        }
      } else {
        // The record is written on every save. This branch used to write it
        // only when the expense had no receipt, so editing an expense that
        // already had one reported "updated" and saved nothing.
        await services.updateExpense(expense);

        // Only a receipt the user removed on this form, and whose id was read
        // for this expense, is deleted.
        if (isDeleted && newReceipt == null && attachmentId != null) {
          await services.deleteExpenseAttachment(attachmentId!);
        }
      }

      return true;
    } catch (e) {
      return false;
    } finally {
      isServerLoading = false;
      isAttachmentChanged = false;
      isDeleted = false;

      notifyListeners();
    }
  }

  selectFileFromDevice({int? id}) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return;
    }
    isAttachmentChanged = true;
    final pf = result.files.first;
    final String name = pf.name;
    final Uint8List bytes = pf.bytes ?? await File(pf.path!).readAsBytes();
    final String mimeType =
        lookupMimeType(name, headerBytes: bytes) ?? 'application/octet-stream';
    final String base64Str = base64Encode(bytes);
    attachment = ExpenseAttachmentModel(
      id: id ?? 0,
      name: name,
      mimetype: mimeType,
      datas: base64Str,
    );

    notifyListeners();
  }

  filteredExpenseList(List<Expense> list) {
    expenses = list;
    notifyListeners();
  }

  ///fetch expense attachment
  getExpenseAttachment(int expenseId) async {
    try {
      isLoading = true;

      final response = await services.getAttachmentOfExpense(expenseId);

      attachment = response;

      // Null when the expense has no receipt. Reading `attachment!.id` here
      // threw for those, and left `attachmentId` holding whatever the previous
      // expense's receipt was.
      attachmentId = response?.id;

      isLoading = false;
      notifyListeners();
    } catch (e) {
      isLoading = false;

      notifyListeners();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  changeFkTogle(int value) {
    fkTogle = value;

    notifyListeners();
  }

  ///pagination of approval

  int currentPageApproval = 1;
  final int pageSizeApproval = 20;
  int totalRecordsApproval = 0;

  int get startCountApproval => totalRecordsApproval == 0
      ? 0
      : ((currentPageApproval - 1) * pageSizeApproval) + 1;

  int get endCountApproval {
    final end = currentPageApproval * pageSizeApproval;
    return end > totalRecordsApproval ? totalRecordsApproval : end;
  }

  String get paginationTextApproval => totalRecordsApproval == 0
      ? '0 of 0'
      : '$startCountApproval–$endCountApproval / $totalRecordsApproval';

  int get totalPagesApproval => totalRecordsApproval == 0
      ? 1
      : (totalRecordsApproval / pageSizeApproval).ceil();

  bool get canGoPreviousApproval => currentPageApproval > 1;

  bool get canGoNextApproval => currentPageApproval < totalPagesApproval;

  emptyApproval() {
    approvalExpense = [];
    notifyListeners();
  }

  /// fetching expense by pagination
  Future<void> loadExpensesApproval({
    bool reset = false,
    bool admin = false,
    bool isApproved = false,
    List<dynamic> filter = const [],
  }) async {
    if (reset) currentPageApproval = 1;

    isLoading = true;
    approvalLoadError = null;
    notifyListeners();

    final offset = (currentPageApproval - 1) * pageSizeApproval;

    try {
      approvalExpense = await services.gettingExpensePagination(
        limit: pageSizeApproval,
        offset: offset,
        isAdmin: admin,
        isApproved: isApproved,
        filter: filter,
      );

      totalRecordsApproval = await services.getExpenseCount(
        isAdmin: admin,
        isApproved: isApproved,
        filter: filter,
      );
    } catch (e) {
      // An empty page rather than the previous one: showing rows that no
      // longer match what was asked for is worse than showing none.
      approvalExpense = [];
      totalRecordsApproval = 0;
      approvalLoadError = ErrorMapper.toAppException(e).message;
    }

    _hasLoadedApprovals = true;
    isLoading = false;
    notifyListeners();
  }

  /// next button

  void nextPageApproval({bool admin = false, bool isApproved = false}) {
    if (!canGoNextApproval) return;
    currentPageApproval++;
    loadExpensesApproval(admin: admin, isApproved: isApproved);
  }

  ///previous button
  void previousPageApproval({bool isAdmin = false, bool isApproved = false}) {
    if (!canGoPreviousApproval) return;
    currentPageApproval--;
    loadExpensesApproval(admin: isAdmin, isApproved: isApproved);
  }

  ///getting user expense

  int currentPage = 1;
  final int pageSize = 20;
  int totalRecords = 0;

  ///start count
  int get startCount =>
      totalRecords == 0 ? 0 : ((currentPage - 1) * pageSize) + 1;

  /// end count
  int get endCount {
    final end = currentPage * pageSize;
    return end > totalRecords ? totalRecords : end;
  }

  ///pagination text
  String get paginationText =>
      totalRecords == 0 ? '0/0' : '$startCount–$endCount / $totalRecords';

  /// total page
  int get totalPages =>
      totalRecords == 0 ? 1 : (totalRecords / pageSize).ceil();

  /// can go previous
  bool get canGoPrevious => currentPage > 1;

  /// can go next
  bool get canGoNext => currentPage < totalPages;

  List<Expense> loadedExpense = [];

  // ---------------------------------------------------------------------
  // Grouping
  // ---------------------------------------------------------------------

  /// The field the list is grouped by, or null for a flat list. Mirrors the
  /// `group_by` context key Odoo's own search view sets.
  String? groupByField;

  /// Section headers, with the server's own counts and sums.
  List<ExpenseGroup> groups = [];

  /// Records per group, filled in as the user opens each section rather than
  /// up front: a grouped list of every expense would be one request per group
  /// on open.
  final Map<String, List<Expense>> groupRecords = {};

  /// Groups whose records are being fetched right now.
  final Set<String> loadingGroups = {};

  bool isLoadingGroups = false;

  bool get isGrouped => groupByField != null;

  void setGroupBy(String? field) {
    if (groupByField == field) return;
    groupByField = field;
    groups = [];
    groupRecords.clear();
    notifyListeners();
  }

  /// Fetches the section headers for [filter] under the current grouping.
  Future<void> loadGroups({
    List<dynamic> filter = const [],
    bool admin = false,
  }) async {
    final field = groupByField;
    if (field == null) return;

    isLoadingGroups = true;
    notifyListeners();

    try {
      groups = await services.gettingExpenseGroups(
        groupByField: field,
        isAdmin: admin,
        domain: filter,
      );
      groupRecords.clear();
    } catch (e) {
      groups = [];
    } finally {
      isLoadingGroups = false;
      notifyListeners();
    }
  }

  /// Fetches one section's records, once.
  Future<void> loadGroupRecords(ExpenseGroup group) async {
    if (groupRecords.containsKey(group.key) ||
        loadingGroups.contains(group.key)) {
      return;
    }

    loadingGroups.add(group.key);
    notifyListeners();

    try {
      groupRecords[group.key] = await services.gettingGroupExpenses(
        domain: group.domain,
      );
    } catch (e) {
      groupRecords[group.key] = [];
    } finally {
      loadingGroups.remove(group.key);
      notifyListeners();
    }
  }

  ///load expense
  Future<void> loadExpenses({
    bool reset = false,
    bool admin = false,
    bool isApproved = false,
    List<dynamic> filter = const [],
  }) async {
    final generation = ++_listLoadGeneration;
    bool isCurrent() => generation == _listLoadGeneration;

    if (reset) currentPage = 1;

    isLoading = true;
    listLoadError = null;
    notifyListeners();
    initialExpense();

    final offset = (currentPage - 1) * pageSize;

    try {
      final page = await services.gettingExpensePagination(
        limit: pageSize,
        offset: offset,
        isAdmin: admin,
        isApproved: isApproved,
        filter: filter,
      );
      if (!isCurrent()) return;

      final count = await services.getExpenseCount(
        isAdmin: admin,
        isApproved: isApproved,
        filter: filter,
      );
      if (!isCurrent()) return;

      loadedExpense = page;
      totalRecords = count;
    } catch (e) {
      // Not for a load that has been replaced: its failure says nothing about
      // the list now being fetched.
      if (!isCurrent()) return;

      // The list is emptied rather than left as it was: a filter that could
      // not be applied must not look like it returned the previous results.
      loadedExpense = [];
      totalRecords = 0;
      listLoadError = ErrorMapper.toAppException(e).message;
    }

    _hasLoadedExpenses = true;
    isLoading = false;
    notifyListeners();
  }

  void nextPage({
    bool admin = false,
    bool isApproved = false,
    List<dynamic> filter = const [],
  }) {
    if (!canGoNext) return;
    currentPage++;
    // The filter travels with the page: without it, paging past the first
    // screenful silently dropped whatever the user had filtered on.
    loadExpenses(admin: admin, isApproved: isApproved, filter: filter);
  }

  ///previous button
  void previousPage({
    bool isAdmin = false,
    bool isApproved = false,
    List<dynamic> filter = const [],
  }) {
    if (!canGoPrevious) return;
    currentPage--;
    loadExpenses(admin: isAdmin, isApproved: isApproved, filter: filter);
  }

  getExpenses(BuildContext context, bool isAdmin) async {
    try {
      isLoading = true;
      totalAmountToSubmit = 0.0;
      totalAmountWaiting = 0.0;
      totalNoDraft = 0;
      totalNoSubmitted = 0;
      totalNoRefused = 0;
      totalPosted = 0;
      totalExpenses = 0;
      totalNoPaid = 0;
      waitingReimbursement = 0;
      totalCompanyExpense = 0;
      totalCompanyRefused = 0;
      totalApproved = 0;
      totalApprovedMy = 0;
      departmentExpense = [];
      pendingApprovalNo = 0;

      final result = await services.gettingExpense();
      expenses = result;

      if (expenses.isEmpty) {
        companyExpense = [];
        notifyListeners();

        return;
      }

      for (final exp in expenses) {
        switch (exp.state) {
          case 'approved':
            waitingReimbursement += exp.totalAmount;
            totalExpenses += exp.totalAmount;
            totalApprovedMy += 1;
            notifyListeners();
            break;

          case 'reported':
            totalAmountToSubmit += exp.totalAmount;
            totalExpenses += exp.totalAmount;
            notifyListeners();
            break;

          case 'draft':
            totalNoDraft += 1;
            totalAmountToSubmit += exp.totalAmount;
            totalExpenses += exp.totalAmount;
            notifyListeners();
            break;

          case 'submitted':
            totalNoSubmitted += 1;
            totalAmountWaiting += exp.totalAmount;
            totalExpenses += exp.totalAmount;
            notifyListeners();
            break;

          case 'refused':
            totalNoRefused += 1;
            totalExpenses += exp.totalAmount;
            notifyListeners();
            break;

          case 'posted':
            totalNoPaid += 1;
            totalPosted += 1;
            totalExpenses += exp.totalAmount;
            notifyListeners();
            break;
          case 'paid':
            totalNoPaid += 1;
            totalExpenses += exp.totalAmount;
            notifyListeners();
            break;

          default:
            totalExpenses += exp.totalAmount;
            notifyListeners();
        }
      }

      ///getting company expense if admin
      await getCompanyExpense(isAdmin);

      notifyListeners();
    } on OdooException catch (e) {
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///refuse action button
  refuseAction(int id, BuildContext context, String msg) async {
    // No loading popup: the caller's dialog button shows the working state.
    try {
      final response = await services.refuseExpense(id, msg);

      if (response) {
        // Refusing moves the same figures as every other action, so it goes
        // through the one refresh path rather than its own pair of calls.
        await refreshAfterExpenseChange(context);
        CustomSnackBar.showSuccess(context, 'Refused expense successfully');

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => HomeScreen()),
          (Route<dynamic> route) => false,
        );
      }
    } on OdooException catch (e) {
      CustomSnackBar.showError(
        context,
        ' ${e.toString().split("message:").last.split(",").first.trim()}',
      );
    }
  }

  ///post journal
  Future<bool> postJournalAction(
    int expenseId,
    int journalId,
    String date, {
    bool isPaidBySelf = true,
  }) async {
    // Only the employee-paid flow opens Odoo's posting wizard, which is what
    // the journal and accounting date are for. A company-paid expense posts
    // straight through and has neither, so requiring a date here used to make
    // it fail silently.
    if (isPaidBySelf && date.isEmpty) {
      return false;
    }
    final formatted = date.isEmpty
        ? ''
        : DateFormat("yyyy-MM-dd").format(DateFormat("d-M-yyyy").parse(date));

    try {
      final response = await services.postJournal(
        'action_post',
        'hr.expense',
        expenseId,
        formatted,
        journalId,
        isPaidBySelf,
      );

      return response;
    } on OdooException catch (e) {
      rethrow;
    }
  }

  /// action button method

  /// Approves through [method], and reports back when Odoo answered with its
  /// duplicate-confirmation wizard instead of approving.
  ///
  /// Returns null on a plain success, or the wizard action Odoo returned,
  /// which the caller confirms with [approveDuplicates].
  Future<Map<String, dynamic>?> approveAction(
    String method,
    String model,
    int id,
  ) async {
    final result = await services.buttonActionResult(id, model, method);
    if (result is Map &&
        result['res_model']?.toString() == 'hr.expense.approve.duplicate') {
      return result.map((key, value) => MapEntry(key.toString(), value));
    }
    return null;
  }

  /// Confirms an approval that Odoo held back because of similar expenses.
  Future<bool> approveDuplicates(Map<String, dynamic> wizardAction) =>
      services.approveDuplicates(wizardAction);

  Future<bool> buttonAction(String method, String model, int id) async {
    try {
      if (method.isEmpty || model.isEmpty) {
        return false;
      }

      final response = await services.buttonAction(id, model, method);
      return response;
    } on OdooException catch (e) {
      rethrow;
    }
  }

  ///getting expense approval only
  gettingApprovalList(OdooClient client) async {
    try {
      isLoading = true;

      expenses = [];

      notifyListeners();
    } catch (e) {
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///getting adminFull expense
  getAdminFullExpense() async {
    try {
      isLoading = true;

      final res = await services.gettingFullExpenseByAdmin();
      expenses = [];

      expenses = res;

      notifyListeners();
    } catch (e) {
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///getting all expense if admin
  getCompanyExpense(bool isAdmin) async {
    try {
      if (isAdmin) {
        final res = await services.getTotalCompany();
        departmentList = await userService.getDepartmentList();

        companyExpense = res;
        for (final exp in companyExpense) {
          totalCompanyExpense += exp.totalAmount;

          switch (exp.state) {
            case 'approved':
              totalApproved += 1;
              notifyListeners();
              break;

            case 'draft':
              pendingApprovalNo += 1;
              notifyListeners();
              break;

            case 'submitted':
              pendingApprovalNo += 1;
              notifyListeners();
              break;

            case 'refused':
              totalCompanyRefused += 1;

              notifyListeners();
              break;

            case 'posted':
              totalApproved += 1;
              notifyListeners();
              break;
            case 'paid':
              totalApproved += 1;
              notifyListeners();
              break;
          }
        }

        departmentExpense = departmentList.map((department) {
          final matches = companyExpense.where(
            (exp) => exp.departmentId == department.id,
          );

          final totalAmount = matches.fold<double>(
            0.0,
            (sum, item) => sum + item.totalAmount,
          );

          return DepartmentExpens(
            id: department.id,
            name: department.name,
            expense: totalAmount,
          );
        }).toList();

        notifyListeners();
        return;
      } else {
        companyExpense = [];
        departmentExpense = [];
        notifyListeners();
      }
    } catch (e) {
      rethrow;
    }
  }

  ///reset
  void reset() {
    /// -------- Core Lists --------
    expenses.clear();
    companyExpense.clear();
    departmentList.clear();
    departmentExpense.clear();
    splitExpenseList.forEach((e) => e.dispose());
    splitExpenseList.clear();
    approvalExpense.clear();
    _initialLoaded = false;
    _isInitialLoading = true;
    _hasLoadedExpenses = false;
    _hasLoadedApprovals = false;
    _hasLoadedPaySlip = false;
    loadedExpense = [];

    /// -------- Totals & Counters --------
    totalAmountToSubmit = 0.0;
    totalAmountWaiting = 0.0;
    waitingReimbursement = 0.0;
    totalExpenses = 0.0;
    totalCompanyExpense = 0.0;

    totalNoDraft = 0;
    totalNoSubmitted = 0;
    totalNoRefused = 0;
    totalApproved = 0;
    totalApprovedMy = 0;
    totalPosted = 0;
    totalNoPaid = 0;
    pendingApprovalNo = 0;
    totalCompanyRefused = 0;

    ///-------- Flags --------
    isLoading = false;
    isServerLoading = false;
    invoiceLoading = false;
    popUpLoading = false;
    isAttachmentChanged = false;
    isDeleted = false;
    isEditable = false;
    errorJournal = false;

    /// -------- Attachment / Invoice --------
    attachment = null;
    attachmentId = null;
    invoice = null;
    moveLine = null;
    paySlip = null;

    /// -------- Journal --------
    totalJournal.clear();
    selectedJournal = null;
    journalDateController.clear();
    refuseReasonController.clear();

    /// -------- Pagination --------
    currentPage = 1;
    totalRecords = 0;

    /// -------- Grouping --------
    /// Cleared with everything else: an account switch must not leave the next
    /// account's list grouped by the previous one's choice, still showing the
    /// sections `read_group` returned for a different user.
    groupByField = null;
    groups = [];
    groupRecords.clear();
    loadingGroups.clear();
    isLoadingGroups = false;

    /// -------- Version --------
    odooVersion = '';

    notifyListeners();
  }

  ///submit expenses

  Future<bool> submitExpense({
    ExpenseAttachmentModel? attachment,
    required int employeeId,
    required String name,
    required double amount,
    required List<int> taxId,
    required String date,
    required int categoryId,
    required String paymentBy,
    String? notes,
    int? employeeCompanyId,
  }) async {
    lastSubmitAttachmentFailed = false;

    if (name.trim().isEmpty || amount <= 0 || date.isEmpty) {
      return false;
    }

    try {
      return await services.addExpense(
        attachment: attachment,
        employeeId: employeeId,
        name: name,
        amount: amount,
        taxId: taxId,
        date: date,
        categoryId: categoryId,
        paymentBy: paymentBy,
        notes: notes,
        employeeCompanyId: employeeCompanyId,
      );
    } on ExpenseAttachmentUploadException {
      // The expense exists, so this is a success with a caveat: reporting it
      // as a failure made the user create it a second time.
      lastSubmitAttachmentFailed = true;
      return true;
    }
  }

  /// True when the last [submitExpense] created the expense but could not
  /// attach its receipt.
  bool lastSubmitAttachmentFailed = false;
}
