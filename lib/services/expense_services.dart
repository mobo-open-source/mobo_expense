import 'package:flutter/foundation.dart';
import 'dart:convert' show base64Decode;
import 'package:intl/intl.dart';
import 'package:mobo_expenses/model/company_expense_model.dart';
import 'package:mobo_expenses/model/expense_attachment_model.dart';
import 'package:mobo_expenses/model/expense_group.dart';
import 'package:mobo_expenses/model/expense_model.dart';
import 'package:mobo_expenses/model/journal_model.dart';
import '../core/services/odoo_group_reader.dart';
import '../core/services/odoo_session_manager.dart';
import '../core/utils/odoo_compat.dart';
import '../model/split_list_model.dart';

/// Thrown by [ExpenseServices.addExpense] when the expense itself was created
/// but its receipt could not be attached.
///
/// Reported separately from a plain `false` on purpose: the record exists, so
/// telling the user "failed" sent them back to press Create again, and the
/// second press made a duplicate.
class ExpenseAttachmentUploadException implements Exception {
  const ExpenseAttachmentUploadException(this.expenseId);

  final int expenseId;

  @override
  String toString() =>
      'Expense $expenseId was created but its receipt was not attached';
}

class ExpenseServices {
  /// Restricts a domain to what the signed-in user may see in this app.
  ///
  /// A plain user only ever sees their own expenses. That is this app's rule
  /// rather than Odoo's: a Team Approver's record rules would let them read
  /// their team's expenses too, and the app deliberately shows them only their
  /// own. An administrator sees everything.
  ///
  /// It lives here, on the way to the server, because the list, its count, the
  /// group summaries and each group's records all have to agree. Keeping it at
  /// the call sites is what let it slip: the restriction used to be dropped
  /// the moment a filter was applied, so filtering *widened* what a user could
  /// see.
  static List<dynamic> scopeToViewer(
    List<dynamic> domain, {
    required bool isAdmin,
    required int? uid,
  }) {
    if (isAdmin || uid == null) return domain;
    return [
      ['employee_id.user_id', '=', uid],
      ...domain,
    ];
  }

  /// Group summaries for the list, straight from Odoo's own group-by.
  ///
  /// [OdooGroupReader] makes the call, because the ORM's group-by API is not
  /// the same on every release: 17 and 18 only have `read_group`, 19 deprecated
  /// it for `formatted_read_group`, and 20 reused the `read_group` name for an
  /// incompatible signature. Whichever it is, each group comes back with the
  /// server's own count and summed amount, rather than counting whatever page
  /// happens to be loaded, and its `__domain`, which is what
  /// [gettingGroupExpenses] uses to fetch the group's records.
  Future<List<ExpenseGroup>> gettingExpenseGroups({
    required String groupByField,
    required bool isAdmin,
    List<dynamic> domain = const [],
  }) async {
    final client = await OdooSessionManager.getClient();
    final userId = client?.sessionId?.userId;

    // Date fields group by month unless told otherwise; saying so explicitly
    // keeps the key in the result predictable across versions.
    final groupSpec = groupByField == 'date' ? 'date:month' : groupByField;

    final rows = await OdooGroupReader.read(
      // Scoped before grouping, so a user grouping by employee sees one
      // group — their own — rather than a row per colleague.
      domain: scopeToViewer(domain, isAdmin: isAdmin, uid: userId),
      groupBy: [groupSpec],
      sums: const ['total_amount'],
    );

    return rows
        .map(
          (row) => ExpenseGroup.fromReadGroup(
            row,
            groupSpec: groupSpec,
            field: groupByField,
          ),
        )
        .toList();
  }

  /// The records inside one group, selected by the `__domain` Odoo handed back
  /// with it.
  Future<List<Expense>> gettingGroupExpenses({
    required List<dynamic> domain,
    int limit = 80,
  }) async {
    final session = await OdooSessionManager.getCurrentSession();

    final res = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': domain,
        'fields': expenseFields(
          isOdoo19OrLater: session?.isOdooAtLeast(19) ?? false,
        ),
        'limit': limit,
        'order': 'date desc',
      },
    });

    return (res as List).map((e) => Expense.fromJson(e)).toList();
  }

  /// The `hr.expense` fields every list in this app reads, for the connected
  /// server.
  ///
  /// Odoo 19 folded the expense report into the expense itself, so
  /// `department_id`, `manager_id` and `split_expense_origin_id` exist only
  /// there, while `sheet_id` exists only on 17 and 18. The untaxed amount is
  /// named differently too: `untaxed_amount` on 19, `untaxed_amount_currency`
  /// on 17 and 18.
  ///
  /// Naming a field the server does not have fails the whole `search_read`,
  /// which is why this is chosen per version — and why the 17/18 path must not
  /// fall back to asking for every field instead, as that is both slower and
  /// fails outright the moment one of them is unreadable for the user.
  static List<String> expenseFields({required bool isOdoo19OrLater}) => [
    'employee_id',
    'description',
    'name',
    'date',
    'tax_ids',
    'product_id',
    'payment_mode',
    'activity_ids',
    'company_id',
    'total_amount',
    'tax_amount',
    'state',
    'message_main_attachment_id',
    // Computed and unstored, but readable on 17, 18 and 19 alike; it is what
    // hides Split for a fixed-price category.
    'product_has_cost',
    if (isOdoo19OrLater) ...[
      'department_id',
      'manager_id',
      'split_expense_origin_id',
      'untaxed_amount',
      'currency_id',
    ] else ...[
      'sheet_id',
      'untaxed_amount_currency',
      'company_currency_id',
    ],
  ];

  ///search expense
  Future gettingSearchExpense(int id, {String typed = ''}) async {
    try {
      final List domain = [];

      domain.add(['employee_id', '=', id]);

      if (typed.trim().isNotEmpty) {
        final amount = double.tryParse(typed);

        if (amount != null) {
          domain.addAll([
            '|',
            ['name', 'ilike', typed],
            ['total_amount', '=', amount],
          ]);
        } else {
          domain.add(['name', 'ilike', typed]);
        }
      }

      var res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': domain,
          'fields': [
            'employee_id',
            'description',
            'name',
            'date',
            'tax_ids',
            'product_id',
            "payment_mode",
            "activity_ids",
            "company_id",

            "total_amount",
            "state",
            "department_id",
            'manager_id',
            'tax_amount',
            'untaxed_amount',
            'manager_id',
            'message_main_attachment_id',
            'split_expense_origin_id',
          ],
        },
      });

      final list = List<Map<String, dynamic>>.from(res as List);

      final expenseList = list.map((item) => Expense.fromJson(item)).toList();

      return expenseList;
    } catch (e) {
      rethrow;
    }
  }

  ///get expense count
  Future<int> getExpenseCount({
    String search = '',
    bool isAdmin = false,
    bool isApproved = false,
    List<dynamic> filter = const [],
  }) async {
    final client = await OdooSessionManager.getClient();

    final userId = client!.sessionId?.userId;
    final List<dynamic> domain = [];

    if (filter.isEmpty) {
      if (!isApproved) {
        if (search.trim().isNotEmpty) {
          final amount = double.tryParse(search);

          if (amount != null) {
            domain.addAll([
              '|',
              ['name', 'ilike', search],
              ['total_amount', '=', amount],
            ]);
          } else {
            domain.add(['name', 'ilike', search]);
          }
        }
      } else {
        domain.add([
          'state',
          'in',
          ['submitted'],
        ]);
      }
    } else {
      domain.addAll(filter);
    }

    final count = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense',
      'method': 'search_count',
      'args': [scopeToViewer(domain, isAdmin: isAdmin, uid: userId)],
      'kwargs': {},
    });

    return count as int;
  }

  ///getting expense sheet

  gettingIdExpenseSheet(int expenseId) async {
    final result = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense',
      'method': 'action_view_sheet',
      'args': [
        [expenseId],
      ],
      'kwargs': {},
    });

    return result['res_id'];
  }

  ///get expense by pagination

  Future gettingExpensePagination({
    required int limit,
    required int offset,
    String search = '',
    bool isAdmin = false,
    bool isApproved = false,
    List<dynamic> filter = const [],
  }) async {
    final client = await OdooSessionManager.getClient();
    final userId = client!.sessionId?.userId;

    try {
      final List<dynamic> domain = [];

      if (filter.isEmpty) {
        if (!isApproved) {
          if (search.trim().isNotEmpty) {
            final amount = double.tryParse(search);

            if (amount != null) {
              domain.addAll([
                '|',
                ['name', 'ilike', search],
                ['total_amount', '=', amount],
              ]);
            } else {
              domain.add(['name', 'ilike', search]);
            }
          }
        } else {
          domain.add([
            'state',
            'in',
            ['submitted'],
          ]);
        }
      } else {
        domain.addAll(filter);
        if (search.trim().isNotEmpty) {
          final amount = double.tryParse(search);

          if (amount != null) {
            domain.addAll([
              '|',
              ['name', 'ilike', search],
              ['total_amount', '=', amount],
            ]);
          } else {
            domain.add(['name', 'ilike', search]);
          }
        }
      }

      final session = await OdooSessionManager.getCurrentSession();

      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': scopeToViewer(domain, isAdmin: isAdmin, uid: userId),
          'fields': expenseFields(
            isOdoo19OrLater: session?.isOdooAtLeast(19) ?? false,
          ),
          'limit': limit,
          'offset': offset,
          'order': 'date desc',
        },
      });

      final list = res as List;
      return list.map((e) => Expense.fromJson(e)).toList();
    } catch (e) {
      // Never swallowed into a null: the caller assigns this straight to a
      // non-nullable list, so a failed filter used to surface as a type error
      // rather than as the failure it was.
      rethrow;
    }
  }

  ///getting expense
  Future gettingExpense() async {
    try {
      final session = await OdooSessionManager.getCurrentSession();

      final client = await OdooSessionManager.getClient();

      final id = client!.sessionId?.userId;

      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['employee_id.user_id', '=', id],
          ],
          'fields': expenseFields(
            isOdoo19OrLater: session?.isOdooAtLeast(19) ?? false,
          ),
        },
      });

      final list = List<Map<String, dynamic>>.from(res as List);
      return list.map((item) => Expense.fromJson(item)).toList();
    } catch (e) {
      rethrow;
    }
  }

  ///detailed expense
  Future gettingSingleExpense(int id) async {
    try {
      var res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', id],
          ],
          'fields': [
            'employee_id',
            'description',
            'name',
            'tax_ids',
            'date',
            'product_id',
            "payment_mode",
            "activity_ids",
            "company_id",
            "total_amount",
            "state",
            "department_id",
            'manager_id',
            'tax_amount',
            'untaxed_amount',
            'manager_id',
            'message_main_attachment_id',
            'split_expense_origin_id',
          ],
        },
      });

      final Map<String, dynamic> result = res[0];

      final expense = Expense.fromJson(result);

      return expense;
    } catch (e) {
      rethrow;
    }
  }

  ///getting approved Expense
  gettingFullApprovalExpense() async {
    try {
      var res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            [
              'state',
              'in',
              ['submitted'],
            ],
          ],
          'fields': [
            'employee_id',
            'description',
            'tax_ids',
            'name',
            'date',
            'product_id',
            "payment_mode",
            "activity_ids",
            "company_id",
            "total_amount",
            "state",
            "department_id",
            'manager_id',
            'tax_amount',
            'untaxed_amount',
            'manager_id',
            'message_main_attachment_id',
            'split_expense_origin_id',
          ],
        },
      });

      final list = List<Map<String, dynamic>>.from(res as List);
      final expenseList = list.map((item) => Expense.fromJson(item)).toList();

      return expenseList;
    } catch (e) {
      rethrow;
    }
  }

  ///getting full expense for admin

  Future gettingFullExpenseByAdmin() async {
    try {
      var res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [],
          'fields': [
            'employee_id',
            'description',
            'tax_ids',
            'name',
            'date',
            'product_id',
            "payment_mode",
            "activity_ids",
            "company_id",
            "total_amount",
            "state",
            "department_id",
            'manager_id',
            'tax_amount',
            'untaxed_amount',
            'manager_id',
            'message_main_attachment_id',
            'split_expense_origin_id',
          ],
        },
      });

      final list = List<Map<String, dynamic>>.from(res as List);
      final expenseList = list.map((item) => Expense.fromJson(item)).toList();

      return expenseList;
    } catch (e) {
      rethrow;
    }
  }

  ///   total company list
  Future<List<CompanyExpenseModel>> getTotalCompany() async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final bool isOdoo18 = !session!.isOdooAtLeast(19);

      /// Fetch expenses
      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [],
          'fields': [
            'id',
            'total_amount',
            'state',
            'employee_id',

            if (!isOdoo18) 'department_id',
            if (!isOdoo18) 'company_id',
          ],
        },
      });

      if (res == null || res is! List) return [];

      List<CompanyExpenseModel> expenses = res
          .map<CompanyExpenseModel>((e) => CompanyExpenseModel.fromJson(e))
          .toList();

      /// Odoo 18 → inject department from hr.employee
      if (isOdoo18) {
        final deptMap = await _getDepartmentsByEmployee(expenses);

        expenses = withDepartments(expenses, deptMap);
      }

      return expenses;
    } catch (e, st) {
      rethrow;
    }
  }

  /// [expenses] with each one given its employee's department from
  /// [departments], which is keyed by employee id.
  @visibleForTesting
  static List<CompanyExpenseModel> withDepartments(
    List<CompanyExpenseModel> expenses,
    Map<int, Map<String, dynamic>> departments,
  ) => expenses.map((e) {
    final dept = departments[e.employeeId] ?? const {'id': 0, 'name': ''};
    return CompanyExpenseModel(
      id: e.id,
      employeeId: e.employeeId,
      totalAmount: e.totalAmount,
      state: e.state,
      departmentId: dept['id'],
      departmentName: dept['name'],
      companyId: e.companyId,
      companyName: e.companyName,
    );
  }).toList();

  /// get department by employee
  Future<Map<int, Map<String, dynamic>>> _getDepartmentsByEmployee(
    List<CompanyExpenseModel> expenses,
  ) async {
    final employeeIds = expenses
        .map((e) => e.employeeId)
        .where((id) => id > 0)
        .toSet()
        .toList();

    if (employeeIds.isEmpty) return {};

    ///calling
    final res = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.employee',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['id', 'in', employeeIds],
          // Former employees' expenses still belong to their department.
          [
            'active',
            'in',
            [true, false],
          ],
        ],
        'fields': ['department_id'],
      },
    });

    if (res == null || res is! List) return {};

    final Map<int, Map<String, dynamic>> map = {};

    for (final e in res) {
      final dept = e['department_id'];
      map[e['id']] = {
        'id': (dept is List && dept.isNotEmpty) ? dept[0] : 0,
        'name': (dept is List && dept.length > 1) ? dept[1] : '',
      };
    }

    return map;
  }

  /// The `ir.attachment` values that store [attachment]'s content against an
  /// expense, with the content under the field this release takes — see
  /// [OdooCompat.attachmentContentField] for why sending `datas` to Odoo 20
  /// silently stores an empty file.
  ///
  /// [withFileSize] is for an update, which has always sent the size along;
  /// Odoo 20 computes it and drops it from a write, so it is left off there.
  static Map<String, dynamic> attachmentValues(
    OdooCompat compat,
    ExpenseAttachmentModel attachment, {
    required int expenseId,
    bool withFileSize = false,
  }) => {
    'name': attachment.name,
    compat.attachmentContentField: attachment.datas,
    'mimetype': attachment.mimetype,
    'res_model': 'hr.expense',
    'type': 'binary',
    'res_id': expenseId,
    if (withFileSize &&
        compat.attachmentAcceptsFileSize &&
        attachment.datas != null)
      'file_size': base64Decode(attachment.datas!).length,
  };

  /// fetching attachment of expense
  getAttachmentOfExpense(int id) async {
    try {
      final compat = await OdooCompat.current();
      var result = await OdooSessionManager.callKwWithCompany({
        'model': 'ir.attachment',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['res_model', '=', 'hr.expense'],
            ['res_id', '=', id],
          ],
          'fields': [
            'id',
            'name',
            'mimetype',
            compat.attachmentContentField,
            'file_size',
          ],
        },
      });

      final data = result as List;

      if (data.isEmpty) {
        return null;
      }
      final attachment = data
          .map((item) => ExpenseAttachmentModel.fromJson(item))
          .toList();
      return attachment[0];
    } catch (e) {
      rethrow;
    }
  }

  /// updating  attachment of expense
  updateAttachment(
    ExpenseAttachmentModel attachment,

    Expense expense, {
    int? attachmentId,
  }) async {
    try {
      final compat = await OdooCompat.current();
      if (attachmentId == null) {
        final res = await OdooSessionManager.callKwWithCompany({
          'model': 'ir.attachment',
          'method': 'create',
          'args': [attachmentValues(compat, attachment, expenseId: expense.id)],
          'kwargs': [],
        });
        await updateExpense(expense);
      } else {
        await updateExpense(expense);

        final res = await OdooSessionManager.callKwWithCompany({
          'model': 'ir.attachment',
          'method': 'write',
          'args': [
            [attachmentId],
            attachmentValues(
              compat,
              attachment,
              expenseId: expense.id,
              withFileSize: true,
            ),
          ],
          'kwargs': [],
        });
      }
    } catch (e) {
      rethrow;
    }
  }

  ///update expense details
  updateExpense(Expense expense) async {
    try {
      final date = expense.date.split('-');
      final updated = "${date[2]}-${date[1]}-${date[0]}";
      final taxIdDomain = expense.taxIds.map((id) => id).toList();
      final companyId = await OdooSessionManager.getSelectedCompanyId();

      final res = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'hr.expense',
          'method': 'write',
          'args': [
            [expense.id],
            {
              'employee_id': expense.employeeId[0],

              'name': expense.name,
              'product_id': expense.productId[0],
              'date': updated,
              'payment_mode': expense.paymentMode,
              'description': expense.description,
              'tax_ids': [
                [6, 0, taxIdDomain],
              ],

              'total_amount': expense.totalAmount,
            },
          ],
          'kwargs': [],
        },
        companyId: companyId,
        allowedCompanyIds: [companyId!],
      );

      return res;
    } catch (e) {
      rethrow;
    }
  }

  /// create  new expense
  Future<bool> addExpense({
    ExpenseAttachmentModel? attachment,
    required int employeeId,
    required String name,
    required double amount,
    required List<int> taxId,
    required String date,
    required categoryId,
    required String paymentBy,
    String? notes,
    int? employeeCompanyId,
  }) async {
    try {
      final formated = DateFormat("dd-MM-yyyy").parse(date);

      final formattedDate =
          '${formated.year}-${formated.month}-${formated.day}';

      final taxIdDOmain = taxId.map((id) => [4, id]).toList();

      // An expense belongs to its employee's company. With several companies
      // enabled the employee may not be in the primary one, and creating under
      // the primary company alone is refused by Odoo's access rules.
      final companyId =
          employeeCompanyId ?? await OdooSessionManager.getSelectedCompanyId();

      final res = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'hr.expense',
          'method': 'create',
          'args': [
            {
              'employee_id': employeeId,
              'name': name,
              'product_id': categoryId,
              'date': formattedDate,
              'description': notes,
              'total_amount_currency': amount,
              'total_amount': amount,
              'payment_mode': paymentBy,
              'tax_ids': taxIdDOmain,
            },
          ],
          'kwargs': {},
        },
        companyId: companyId,
        allowedCompanyIds: [companyId!],
      );

      // From here on the expense exists, so a failure must not read as "not
      // created".
      if (attachment != null) {
        try {
          final compat = await OdooCompat.current();
          await OdooSessionManager.callKwWithCompany({
            'model': 'ir.attachment',
            'method': 'create',
            'args': [attachmentValues(compat, attachment, expenseId: res)],
            'kwargs': [],
          });
        } catch (_) {
          throw ExpenseAttachmentUploadException(res is int ? res : 0);
        }
      }

      return true;
    } on ExpenseAttachmentUploadException {
      rethrow;
    } catch (e) {
      return false;
    }
  }

  /// The ids of every expense that came out of the same split as [id].
  ///
  /// Odoo 19 only: `action_open_split_expense` and the `split_expense_origin_id`
  /// it searches on were both introduced in 19, and 17/18 have no notion of
  /// linking an expense back to the split it came from.
  ///
  /// The action is built by `_get_records_action`, which only carries a
  /// `domain` when it matched two or more records — a single match comes back
  /// as `res_id` with no domain at all, and neither shape may be assumed.
  Future<List<int>> gettingSplitExpense(int id) async {
    final res = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense',
      'method': 'action_open_split_expense',
      'args': [
        [id],
      ],
      'kwargs': {},
    });

    if (res is! Map) return const [];

    final domain = res['domain'];
    if (domain is List) {
      for (final leaf in domain) {
        if (leaf is List && leaf.length == 3 && leaf[0] == 'id') {
          final values = leaf[2];
          if (values is List) return values.whereType<int>().toList();
        }
      }
    }

    final resId = res['res_id'];
    if (resId is int && resId != 0) return [resId];

    return const [];
  }

  ///delete expense attachment
  deleteExpenseAttachment(int id) async {
    final res = await OdooSessionManager.callKwWithCompany({
      'model': 'ir.attachment',
      'method': 'unlink',
      'args': [
        [id],
      ],
      'kwargs': {},
    });
  }

  /// delete items
  Future deleteItems(int id, String model) async {
    try {
      final res = await OdooSessionManager.callKwWithCompany({
        'model': model,
        'method': 'unlink',
        'args': [
          [id],
        ],
        'kwargs': {},
      });

      return true;
    } catch (e) {
      rethrow;
    }
  }

  ///refuse expense
  ///
  /// [targetId] is what the refuse wizard is opened for: the expense on 19 and
  /// 20, the report (`hr.expense.sheet`) on 17 and 18.
  ///
  /// The wizard learns its targets differently per release, and getting it
  /// wrong is silent — the wizard is created and "refuses" an empty set:
  ///
  /// * 17 and 18 — `default_get` copies `active_ids` into `sheet_ids`.
  /// * 19 — `default_get` copies `active_ids` into `expense_ids`.
  /// * 20 — there is no `default_get` any more. `hr.expense.action_refuse` opens
  ///   the wizard with `default_expense_ids` in its context, and `active_ids`
  ///   is ignored entirely.
  ///
  /// So 19 and 20 both get the expense written onto the wizard explicitly, and
  /// 20 additionally goes through `action_refuse`, which is where Odoo checks
  /// that this user may refuse the expense at all.
  Future<bool> refuseExpense(int targetId, String msg) async {
    try {
      final compat = await OdooCompat.current();

      final context = <String, dynamic>{
        'active_id': targetId,
        'active_ids': [targetId],
      };
      final values = <String, dynamic>{'reason': msg};

      if (compat.refuseWizardNeedsExplicitExpenses) {
        final action = await OdooSessionManager.callKwWithCompany({
          'model': 'hr.expense',
          'method': 'action_refuse',
          'args': [
            [targetId],
          ],
          'kwargs': {},
        });
        if (action is Map && action['context'] is Map) {
          for (final entry in (action['context'] as Map).entries) {
            context[entry.key.toString()] = entry.value;
          }
        }
        context['default_expense_ids'] ??= [targetId];
      }
      if (compat.refuseWizardHasExpenseIds) {
        values['expense_ids'] = [
          [
            6,
            0,
            [targetId],
          ],
        ];
      }

      final createRes = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense.refuse.wizard',
        'method': 'create',
        'args': [values],
        'kwargs': {'context': context},
      });
      await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense.refuse.wizard',
        'method': 'action_refuse',
        'args': [
          [createRes],
        ],
        'kwargs': {'context': context},
      });

      return true;
    } catch (e) {
      // Raised rather than turned into `false`: the caller has nothing to say
      // about a bare failure, whereas Odoo's own message ("You cannot refuse…")
      // is exactly what the user needs.
      rethrow;
    }
  }

  ///button actions
  /// Runs [method] and hands back whatever Odoo returned.
  ///
  /// Most workflow buttons return nothing, but some answer with an action to
  /// open — approving an expense that has duplicates returns the
  /// `hr.expense.approve.duplicate` wizard instead of approving it — and the
  /// caller has to see that rather than report a success that never happened.
  Future<dynamic> buttonActionResult(
    int id,
    String model,
    String method,
  ) async {
    final companyId = await OdooSessionManager.getSelectedCompanyId();

    return OdooSessionManager.callKwWithCompany(
      {
        'model': model,
        'method': method,
        'args': [
          [id],
        ],
        'kwargs': {},
      },
      companyId: companyId,
      allowedCompanyIds: [companyId!],
    );
  }

  /// Confirms an approval Odoo held back because it found similar expenses,
  /// by running the wizard its action described — the same thing the web
  /// client does when the user presses Approve in that dialog.
  Future<bool> approveDuplicates(Map<String, dynamic> wizardAction) async {
    final model = wizardAction['res_model']?.toString() ?? '';
    if (model.isEmpty) return false;

    final rawContext = wizardAction['context'];
    final context = rawContext is Map
        ? rawContext.map((key, value) => MapEntry(key.toString(), value))
        : <String, dynamic>{};

    final wizardId = await OdooSessionManager.callKwWithCompany({
      'model': model,
      'method': 'create',
      'args': [const <String, dynamic>{}],
      'kwargs': {'context': context},
    });

    await OdooSessionManager.callKwWithCompany({
      'model': model,
      'method': 'action_approve',
      'args': [
        [wizardId],
      ],
      'kwargs': {'context': context},
    });
    return true;
  }

  buttonAction(int id, String model, String method) async {
    try {
      final companyId = await OdooSessionManager.getSelectedCompanyId();

      final res = await OdooSessionManager.callKwWithCompany(
        {
          'model': model,
          'method': method,
          'args': [
            [id],
          ],
          'kwargs': {},
        },
        companyId: companyId,
        allowedCompanyIds: [companyId!],
      );

      return true;
    } catch (e) {
      rethrow;
    }
  }

  ///post journal
  postJournal(
    String method,
    String model,
    int expensId,
    String date,
    int journalId,
    bool isPaidBySelf,
  ) async {
    try {
      final companyId = await OdooSessionManager.getSelectedCompanyId();

      final res = await OdooSessionManager.callKwWithCompany(
        {
          'model': model,
          'method': method,
          'args': [
            [expensId],
          ],
          'kwargs': {},
        },
        companyId: companyId,
        allowedCompanyIds: [companyId!],
      );

      if (isPaidBySelf) {
        final String wizardModel = res['res_model'];
        final dynamic resId = res['res_id'];
        final Map context = res['context'] ?? {};

        final r = await OdooSessionManager.callKwWithCompany({
          'model': wizardModel,
          'method': 'write',
          'args': [
            [resId],
            {'employee_journal_id': journalId, 'accounting_date': date},
          ],
          'kwargs': {},
        });

        final postingJournal = await OdooSessionManager.callKwWithCompany(
          {
            'model': wizardModel,
            'method': 'action_post_entry',
            'args': [
              [resId],
            ],
            'kwargs': {'context': context},
          },
          companyId: companyId,
          allowedCompanyIds: [companyId],
        );
      }
      return true;
    } catch (e) {
      rethrow;
    }
  }

  /// Opens Odoo's split wizard for [id] and returns it with its lines.
  ///
  /// `action_split_wizard` behaves the same on 17, 18 and 19: it creates a
  /// `hr.expense.split.wizard` plus exactly two `hr.expense.split` lines, each
  /// holding half the original amount. Odoo 19 additionally raises a UserError
  /// for an expense that is already posted or that the user may not edit —
  /// which is why this no longer swallows exceptions, as that message is the
  /// only explanation the user gets.
  Future<SplitWizardSession> splitExpense(int id) async {
    final res = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense',
      'method': 'action_split_wizard',
      'args': [
        [id],
      ],
      'kwargs': {},
    });

    final int wizardId = res['res_id'];
    final Map context = res['context'] ?? {};

    final wizards = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense.split.wizard',
      'method': 'read',
      'args': [
        [wizardId],
        ['total_amount_currency_original', 'currency_id'],
      ],
      'kwargs': {},
    });

    final wizard = (wizards as List).first as Map;
    final currency = wizard['currency_id'];

    final lines = await _readSplitLines(wizardId, context);

    return SplitWizardSession(
      wizardId: wizardId,
      lines: lines,
      originalAmount:
          (wizard['total_amount_currency_original'] as num?)?.toDouble() ?? 0,
      currencyId: currency is List && currency.isNotEmpty
          ? currency[0] as int?
          : null,
    );
  }

  /// The wizard's lines, newest ordering left to Odoo.
  Future<List<SplitExpense>> _readSplitLines(
    int wizardId, [
    Map context = const {},
  ]) async {
    final lines = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense.split',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['wizard_id', '=', wizardId],
        ],
        'fields': const [
          'id',
          'name',
          'employee_id',
          'total_amount_currency',
          'tax_amount_currency',
          'product_id',
          'product_has_cost',
          'tax_ids',
          'currency_id',
          'company_id',
          'expense_id',
          'wizard_id',
        ],
        'context': context,
      },
    });

    return (lines as List)
        .map((line) => SplitExpense.fromJson(Map<String, dynamic>.from(line)))
        .toList();
  }

  /// Adds one more line to an open wizard, seeded from [template] the way
  /// Odoo's `default_get` seeds it from the expense being split.
  Future<SplitExpense> addSplitLine({
    required int wizardId,
    required SplitExpense template,
  }) async {
    final createdIds = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense.split',
      'method': 'create',
      'args': [
        [
          {
            'wizard_id': wizardId,
            'expense_id': template.expenseId,
            'name': template.name,
            'product_id': template.productId,
            'company_id': template.companyId,
            'currency_id': template.currencyId,
            'employee_id': template.employeeId,
            'total_amount_currency': 0.0,
            'tax_ids': [
              [6, 0, template.taxIds],
            ],
          },
        ],
      ],
      'kwargs': {},
    });

    final id = (createdIds is List ? createdIds.first : createdIds) as int;
    final read = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense.split',
      'method': 'read',
      'args': [
        [id],
        const [
          'id',
          'name',
          'employee_id',
          'total_amount_currency',
          'tax_amount_currency',
          'product_id',
          'product_has_cost',
          'tax_ids',
          'currency_id',
          'company_id',
          'expense_id',
          'wizard_id',
        ],
      ],
      'kwargs': {},
    });

    return SplitExpense.fromJson(
      Map<String, dynamic>.from((read as List).first as Map),
    );
  }

  /// Removes a line from an open wizard.
  Future<void> removeSplitLine(int lineId) async {
    await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense.split',
      'method': 'unlink',
      'args': [
        [lineId],
      ],
      'kwargs': {},
    });
  }

  ///submit the splitting expense
  submitSplitting(int wizardId) async {
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense.split.wizard',
        'method': 'action_split_expense',
        'args': [
          [wizardId],
        ],
        'kwargs': {},
      });
    } catch (e) {
      rethrow;
    }
  }

  /// Writes the edited lines back to the wizard.
  ///
  /// The amount is the whole point of splitting, and it used to be left out —
  /// only `employee_id` was written, so every split silently kept Odoo's
  /// default half-and-half regardless of what the user typed.
  Future<void> editingSplitLines(List<SplitExpense> list) async {
    for (final line in list) {
      await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense.split',
        'method': 'write',
        'args': [
          [line.id],
          {
            'employee_id': line.employeeId,
            'name': line.name,
            'total_amount_currency': line.totalAmountCurrency,
          },
        ],
        'kwargs': {},
      });
    }
  }

  /// Odoo's own guard on whether the split may be submitted: the lines have to
  /// add back up to the original amount. `action_split_expense` does not check
  /// this server-side — the web client just disables the button — so a client
  /// that skips the check writes expenses that do not sum to the original.
  Future<bool> isSplitPossible(int wizardId) async {
    final res = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense.split.wizard',
      'method': 'read',
      'args': [
        [wizardId],
        ['split_possible'],
      ],
      'kwargs': {},
    });

    return ((res as List).first as Map)['split_possible'] == true;
  }

  /// Purchase journals for the active company.
  ///
  /// Present on 17, 18 and 19 alike. Failures are raised rather than swallowed:
  /// this used to return null on error, which the caller then assigned straight
  /// to a non-nullable list, turning a server error into an unrelated type
  /// error further up.
  Future<List<JournalModel>> gettingPurchaseJournal() async {
    final companyId = await OdooSessionManager.getSelectedCompanyId();

    final res = await OdooSessionManager.callKwWithCompany(
      {
        'model': "account.journal",
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ["type", '=', 'purchase'],
          ],
          'fields': [
            'code',
            'type',
            'display_name',
            'id',
            'default_account_id',
          ],
        },
      },
      companyId: companyId,
      allowedCompanyIds: [companyId!],
    );

    return (res as List)
        .map(
          (single) => JournalModel.fromJson(Map<String, dynamic>.from(single)),
        )
        .toList();
  }

  /// The journal Odoo itself would preselect: the company's configured expense
  /// journal, falling back to the closest parent company's.
  ///
  /// `res.company.expense_journal_id` exists on 17, 18 and 19, and on 19 it is
  /// what `hr.expense.post.wizard._default_journal_id` reads before falling
  /// back to the first purchase journal.
  Future<int?> gettingCompanyExpenseJournalId() async {
    try {
      final companyId = await OdooSessionManager.getSelectedCompanyId();
      if (companyId == null) return null;

      final res = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'res.company',
          'method': 'read',
          'args': [
            [companyId],
            ['expense_journal_id'],
          ],
          'kwargs': {},
        },
        companyId: companyId,
        allowedCompanyIds: [companyId],
      );

      final value = ((res as List).first as Map)['expense_journal_id'];
      return value is List && value.isNotEmpty ? value[0] as int? : null;
    } catch (e) {
      // Only a preselection: if the company cannot be read, the caller falls
      // back to the first purchase journal rather than failing the post.
      return null;
    }
  }

  ///fetching state of expense

  gettingState(int expenseId) async {
    final result = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense',
      'method': 'action_view_sheet',
      'args': [
        [expenseId],
      ],
      'kwargs': {},
    });

    final id = result['res_id'];

    final expenseState = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense.sheet',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': [
          ['id', '=', id],
        ],
        'fields': ['state'],
      },
    });

    final exState = expenseState as List;

    final state = exState[0]['state'];

    return state;
  }
}
