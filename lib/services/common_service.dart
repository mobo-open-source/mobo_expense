import 'package:mobo_expenses/model/categories_full.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import '../core/services/odoo_group_reader.dart';
import '../core/services/odoo_session_manager.dart';
import '../model/expense_model.dart';
import '../model/tax_model.dart';
import 'expense_services.dart';

class CommonServices {
  ///fetch tax by company
  gettingTaxByCompany() async {
    try {
      final companyId = await OdooSessionManager.getSelectedCompanyId();

      final records = await OdooSessionManager.callKwWithCompany(
        {
          'model': "account.tax",
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['type_tax_use', '=', 'purchase'],
            ],
            'fields': ['id', 'display_name'],
          },
        },
        companyId: companyId,
        allowedCompanyIds: [companyId!],
      );

      final result = records as List;

      final taxes = result.map((item) => TaxModel.fromJson(item)).toList();

      return taxes;
    } catch (e) {}
  }

  ///fetch complete tax
  gettingTaxByFullCompany() async {
    try {
      final records = await OdooSessionManager.callKwWithCompany({
        'model': "account.tax",
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['type_tax_use', '=', 'purchase'],
          ],
          'fields': ['id', 'display_name'],
        },
      });

      final result = records as List;

      final taxes = result.map((item) => TaxModel.fromJson(item)).toList();

      return taxes;
    } catch (e) {}
  }

  ///fetch single category
  Future<CategoriesFullModel?> getSingleCategory(int id) async {
    try {
      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'product.product',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', id],
          ],
          // Named, not left to "every field": a product carries five image
          // sizes plus avatars, which Odoo 20 serves as `{content, size}`
          // dicts, and the optional fields it also returns (the re-invoice
          // policy is `expense_policy` on 17–19 and `reinvoice_policy` on 20,
          // and exists only with `sale`) are not read anywhere.
          'fields': [
            'id',
            'name',
            'default_code',
            'description',
            'lst_price',
            'standard_price',
            'supplier_taxes_id',
            'categ_id',
            'image_1920',
          ],
        },
      });

      if (res is! List || res.isEmpty) return null;

      final raw = res[0] as Map<String, dynamic>;

      final categories = CategoriesFullModel.fromJson(raw);

      String tax = '';

      List<dynamic> taxId = [];

      if (raw['supplier_taxes_id'] is List &&
          (raw['supplier_taxes_id'] as List).isNotEmpty) {
        taxId = raw['supplier_taxes_id'] as List;

        final taxRes = await OdooSessionManager.callKwWithCompany({
          'model': 'account.tax',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['id', 'in', taxId],
            ],
            'fields': ['id', 'display_name'],
          },
        });

        if (taxRes is List && taxRes.isNotEmpty) {
          tax = taxRes.map((single) => single['display_name']).join(' , ');
        }
      }

      final newCategory = categories.copyWith(supplierTaxes: tax, taxId: taxId);

      return newCategory;
    } catch (e, st) {
      return null;
    }
  }

  ///update category
  updateCategory(dynamic data, int id) async {
    try {
      var result = await OdooSessionManager.callKwWithCompany({
        'model': 'product.product',
        'method': 'write',
        'args': [
          [id],
          data,
        ],
        'kwargs': {},
      });
    } catch (e) {
      rethrow;
    }
  }

  ///fetch category count

  Future<int> getCategoryCount() async {
    final count = await OdooSessionManager.callKwWithCompany({
      'model': 'product.product',
      'method': 'search_count',
      'args': [
        [
          ['can_be_expensed', '=', true],
        ],
      ],
      'kwargs': {},
    });

    return count as int;
  }

  /// fetch total category
  getTotalCategory({required int limit, required int offset}) async {
    try {
      var res = await OdooSessionManager.callKwWithCompany({
        'model': 'product.product',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['can_be_expensed', '=', true],
          ],
          'fields': ['id', 'name', 'image_1920', "default_code"],
          'limit': limit,
          'offset': offset,
        },
      });
      final data = res as List;
      final category = data
          .map((data) => ExpenseCategory.fromJson(data))
          .toList();

      return category;
    } catch (e) {}
  }

  ///fetch search employee
  /// [limit] is what the pickers show at once. Three was enough to make the
  /// filter's employee list look broken — it is a picker, not a preview.
  getSearchEmployee({int limit = 20, int offset = 0, String typed = ''}) async {
    try {
      final companyId = await OdooSessionManager.getSelectedCompanyId();
      // Every company the user has ticked in the company switcher, not just
      // the primary one: with several enabled, their employees are all
      // selectable. Falls back to the primary company alone, and to no company
      // filter when none is known (`in [null, false]` would match nothing but
      // company-less employees).
      final allowed = await OdooSessionManager.getSelectedAllowedCompanyIds();
      final companyIds = <int>{if (companyId != null) companyId, ...allowed};
      final domain = <dynamic>[
        if (companyIds.isNotEmpty)
          [
            'company_id',
            'in',
            [...companyIds, false],
          ],
        if (typed.isNotEmpty) ['name', 'ilike', typed],
      ];

      var res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.employee',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': domain,
          'fields': [
            'name',
            'id',
            'company_id',
            'work_phone',
            'image_1920',
          ],
          'limit': limit,
          'offset': offset,
        },
      });

      final data = res as List;

      final empl = data.map((data) => Employee.fromJson(data)).toList();

      return empl;
    } catch (_) {
      return <Employee>[];
    }
  }

  /// filtering
  filtering(List<dynamic> domain) async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      var res = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': domain,
          // department_id, manager_id, untaxed_amount and
          // split_expense_origin_id exist only on Odoo 19; naming them on 17
          // or 18 fails the whole read.
          'fields': ExpenseServices.expenseFields(
            isOdoo19OrLater: session?.isOdooAtLeast(19) ?? false,
          ),
        },
      });

      final list = List<Map<String, dynamic>>.from(res as List);
      final expenseList = list.map((item) => Expense.fromJson(item)).toList();

      return expenseList;
    } catch (e) {}
  }

  ///calculate tax
  calculateTax(List<TaxModel> taxId, double amount) async {
    final taxIds = taxId.map((tax) => tax.id).toList();

    try {
      final companyId = await OdooSessionManager.getSelectedCompanyId();

      final result = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'account.tax',
          'method': 'compute_all',
          'args': [taxIds],
          'kwargs': {'price_unit': amount},
        },
        companyId: companyId,
        allowedCompanyIds: [companyId!],
      );

      double totalTax = 0.0;

      for (final tax in result['taxes']) {
        totalTax += (tax['amount'] as num).toDouble();
      }

      return totalTax;
    } catch (e) {}
  }

  /// adding category
  Future<void> addingCategory(dynamic data) async {
    try {
      final companyId = await OdooSessionManager.getSelectedCompanyId();

      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'product.product',
        'method': 'create',
        'args': [data],
        'kwargs': {
          'context': {'default_can_be_expensed': 1},
        },
      });
    } catch (e) {
      rethrow;
    }
  }

  ///getting   productCategory

  gettingTypedCategory() async {
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'product.category',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': ["id", 'display_name'],
        },
      });

      final response = result as List;
      return result;
    } catch (e) {}
  }

  ///groupByServices
  ///
  /// [fields] are the fields to sum. The call itself is made by
  /// [OdooGroupReader], because 17/18, 19 and 20 each answer a different
  /// group-by API; what comes back is one `read_group`-shaped row per group.
  readGroupCommon({
    required List domain,
    required List<String> fields,
    required List<String> groupBy,
    Map<String, dynamic>? context,
  }) async {
    try {
      return await OdooGroupReader.read(
        domain: domain,
        groupBy: groupBy,
        sums: fields,
        context: context,
      );
    } catch (e) {
      rethrow;
    }
  }
}
