import 'package:flutter/material.dart';

/// One line of Odoo's `hr.expense.split` wizard.
///
/// The field set matches what the wizard's own list view exposes on 17, 18 and
/// 19 — the model is identical across all three, apart from readonly approval
/// fields 19 adds and defaults itself.
class SplitExpense {
  SplitExpense({
    required this.id,
    required this.name,
    this.employeeId,
    this.employeeName,
    required this.totalAmountCurrency,
    this.taxAmountCurrency = 0,
    this.productId,
    this.productName,
    this.currencyId,
    this.productHasCost = false,
    this.taxIds = const [],
    this.companyId,
    this.expenseId,
    this.wizardId,
    this.wizardModel,
  }) {
    nameController = TextEditingController(text: name);
    employeeController = TextEditingController(text: employeeName ?? '');
    amountController = TextEditingController(
      text: _formatAmount(totalAmountCurrency),
    );

    /// Typing over a chosen employee clears the id, so a half-typed name can
    /// never be submitted as if it were a real selection.
    employeeController.addListener(() {
      if (employeeController.text != employeeName) {
        employeeId = null;
        employeeName = null;
      }
    });
  }

  factory SplitExpense.fromJson(Map<String, dynamic> json) {
    List<dynamic>? many2one(dynamic value) =>
        value is List && value.length >= 2 ? value : null;

    final employee = many2one(json['employee_id']);
    final product = many2one(json['product_id']);
    final currency = many2one(json['currency_id']);
    final wizard = many2one(json['wizard_id']);
    final company = many2one(json['company_id']);
    final expense = many2one(json['expense_id']);

    return SplitExpense(
      id: json['id'] ?? 0,
      name: (json['name'] ?? '').toString(),
      employeeId: employee?[0] as int?,
      employeeName: employee?[1]?.toString(),
      totalAmountCurrency: _toDouble(json['total_amount_currency']),
      taxAmountCurrency: _toDouble(json['tax_amount_currency']),
      productId: product?[0] as int?,
      productName: product?[1]?.toString(),
      currencyId: currency?[0] as int?,
      productHasCost: json['product_has_cost'] == true,
      taxIds: (json['tax_ids'] as List?)?.cast<int>() ?? const [],
      companyId: company?[0] as int?,
      expenseId: expense?[0] as int?,
      wizardId: wizard?[0] as int?,
      wizardModel: wizard?[1]?.toString(),
    );
  }

  final int id;
  String name;
  int? employeeId;
  String? employeeName;
  double totalAmountCurrency;
  double taxAmountCurrency;
  final int? productId;
  final String? productName;
  final int? currencyId;

  /// Odoo makes the amount readonly when the category carries a fixed cost, so
  /// the field is locked here for the same reason.
  final bool productHasCost;

  final List<int> taxIds;
  final int? companyId;
  final int? expenseId;
  final int? wizardId;
  final String? wizardModel;

  late final TextEditingController nameController;
  late final TextEditingController employeeController;
  late final TextEditingController amountController;

  /// The amount currently typed into the line, or 0 when it is not a number.
  double get typedAmount =>
      double.tryParse(amountController.text.trim().replaceAll(',', '.')) ?? 0;

  bool get hasEmployee => employeeId != null;

  /// Pulls the edited values off the controllers and onto the model, ready to
  /// be written back to the wizard line.
  void syncFromControllers() {
    name = nameController.text.trim();
    totalAmountCurrency = typedAmount;
  }

  void selectEmployee({required int id, required String name}) {
    employeeId = id;
    employeeName = name;
    employeeController.text = name;
  }

  void dispose() {
    nameController.dispose();
    employeeController.dispose();
    amountController.dispose();
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  /// Trims the trailing ".0" Odoo's monetary values arrive with, without
  /// touching genuine decimals.
  static String _formatAmount(double value) {
    final text = value.toStringAsFixed(2);
    return text.endsWith('.00') ? text.substring(0, text.length - 3) : text;
  }
}

/// Everything one opening of the split wizard hands back.
///
/// `action_split_wizard` creates the wizard and exactly two half-amount lines
/// on 17, 18 and 19 alike; [originalAmount] is the wizard's
/// `total_amount_currency_original`, which the split has to add back up to
/// before Odoo will accept it.
class SplitWizardSession {
  const SplitWizardSession({
    required this.wizardId,
    required this.lines,
    required this.originalAmount,
    this.currencyId,
  });

  final int wizardId;
  final List<SplitExpense> lines;
  final double originalAmount;
  final int? currencyId;
}
