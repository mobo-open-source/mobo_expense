import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/user_model.dart';
import 'package:mobo_expenses/services/user_services.dart';

import '../core/utils/snackbar.dart';

class UserProvider extends ChangeNotifier {
  Uint8List? image;
  bool isLoading = false;
  UserModel? user;
  Employee? currentEmployee;

  bool isAdmin = false;

  /// set admin or user
  setAdmin(bool value) {
    isAdmin = value;
    notifyListeners();
  }

  final userServices = UserServices();

  ///checking current role of user
  ///
  /// Only Odoo's Expenses *Administrator* group makes an admin here; every
  /// other internal user is a plain app user. A server that cannot answer
  /// leaves the user with the lesser role instead of failing the sign-in —
  /// this used to rethrow, which sent a user who had just authenticated
  /// successfully back to the server-setup screen.
  Future<void> checkCurrentUserRole() async {
    isAdmin = await userServices.checkingAdmin();
    notifyListeners();
    rememberRole(isAdmin);
  }

  /// Preference key for the last resolved role. Startup reads it to draw the
  /// right set of bottom-bar tabs before the role has been fetched again.
  static const String cachedAdminKey = 'cached_is_admin';

  static Future<void> rememberRole(bool admin) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(cachedAdminKey, admin);
    } catch (_) {
      // Only a startup nicety; the role itself is always re-fetched.
    }
  }

  ///fetch current employee details
  getCurrentEmployee(BuildContext context, int id) async {
    try {
      isLoading = true;

      final res = await userServices.gettingCurrentEmployee();

      // Null when this user has no employee record of their own, which is
      // allowed for approvers: they work on other people's expenses.
      currentEmployee = res;

      notifyListeners();
    } catch (e) {
      showSnackBar(
        context,
        'error,fetching employee error',
        backgroundColor: Colors.red,
      );
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///fetching user details
  getUserDetails(BuildContext context) async {
    try {
      isLoading = true;

      final userdetails = await userServices.gettingUserDetails();

      // A user without a profile photo has no image_1920 (Odoo sends false),
      // so this must not assume one: throwing here aborted the dashboard's
      // initial load before the expenses were fetched, leaving every count 0.
      final encoded = userdetails?.image1920;
      image = encoded == null ? null : base64Decode(encoded);

      user = userdetails;

      notifyListeners();
    } catch (e) {
      showSnackBar(
        context,
        'error,fetching user details error',
        backgroundColor: Colors.red,
      );
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  ///greetings
  String getGreeting() {
    final currentTime = DateTime.now();
    final hour = currentTime.hour;

    if (hour >= 5 && hour < 12) {
      return 'Good Morning';
    } else if (hour >= 12 && hour < 18) {
      return 'Good Afternoon';
    } else {
      return 'Good Evening';
    }
  }
}
