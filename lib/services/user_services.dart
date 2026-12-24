import 'dart:async';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/department_model.dart';
import 'package:mobo_expenses/model/user_model.dart';

import '../core/services/expense_access_service.dart';
import '../core/services/odoo_session_manager.dart';

class UserServices {
  ///fetching user details
  Future<UserModel?> gettingUserDetails() async {
    try {
      final session = await OdooSessionManager.getCurrentSession();

      final companyId = await OdooSessionManager.getSelectedCompanyId();

      final employees = await OdooSessionManager.callKwWithCompany(
        {
          'model': 'res.users',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['id', '=', session!.userId],
            ],
            'fields': [
              'name',
              'job_title',
              'image_1920',
              'work_email',
              'work_phone',
              'employee_id',
              'id',
            ],
          },
        },
        companyId: companyId,
        allowedCompanyIds: [companyId!],
      );

      final Map<String, dynamic> emp = employees[0];

      final users = UserModel.fromJson(emp);

      return users;
    } catch (e) {
      rethrow;
    }
  }

  ///checking admin
  ///
  /// Delegates to [ExpenseAccessService], which resolves the role from the
  /// backend's Expenses groups: only Odoo's Expenses *Administrator*
  /// (`hr_expense.group_hr_expense_manager`) is an admin in this app, every
  /// other internal user — Employee, Team Approver, All Approver — is a user.
  ///
  /// Always answers with a bool. It used to return null when the client had no
  /// user id, and rethrow whatever the probe threw; both landed in
  /// [UserProvider.isAdmin], where the first crashed on the null and the
  /// second dropped the user back on the server-setup screen after a perfectly
  /// good login.
  Future<bool> checkingAdmin() async {
    return ExpenseAccessService().isAdministrator();
  }

  ///fetch department List
  Future getDepartmentList() async {
    try {
      final db = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.department',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [],
          'fields': ['id', 'name'],
        },
      });

      List<Department> departments = (db as List)
          .map((e) => Department.fromJson(e))
          .toList();

      return departments;
    } catch (e) {
      rethrow;
    }
  }

  ///fetch current employee details
  Future gettingCurrentEmployee({bool selected = false, int id = 0}) async {
    try {
      final client = await OdooSessionManager.getClient();

      final companyId = await OdooSessionManager.getSelectedCompanyId();

      final userId = client!.sessionId?.userId;

      List<dynamic> res = [];

      if (!selected) {
        final resp = await OdooSessionManager.callKwWithCompany({
          'model': 'hr.employee',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['user_id', '=', userId],
              [
                'company_id',
                'in',
                [companyId, false],
              ],
            ],
            'fields': ['name', 'id', 'company_id', 'work_phone', 'image_1920'],
          },
        });
        res = resp;
      } else {
        // A specific employee, so every company the user has ticked counts,
        // not just the primary one: an expense from another enabled company
        // would otherwise open with its employee blank.
        final allowed = await OdooSessionManager.getSelectedAllowedCompanyIds();
        final companyIds = <int>{if (companyId != null) companyId, ...allowed};
        final resp = await OdooSessionManager.callKwWithCompany({
          'model': 'hr.employee',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['id', '=', id],
              if (companyIds.isNotEmpty)
                [
                  'company_id',
                  'in',
                  [...companyIds, false],
                ],
            ],
            'fields': ['name', 'id', 'company_id', 'work_phone', 'image_1920'],
          },
        });

        res = resp;
      }

      // No match is a real state, not a failure: a user whose employee lives
      // in another company, or who has none at all, used to crash here on
      // `res[0]` and surface as an unexplained error.
      if (res.isEmpty) return null;

      final Map<String, dynamic> emp = res[0];

      final employee = Employee.fromJson(emp);

      return employee;
    } catch (e) {
      rethrow;
    }
  }
}
