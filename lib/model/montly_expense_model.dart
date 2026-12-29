class MonthlyAmountModel {
  final String month;
  final double amount;

  MonthlyAmountModel({required this.month, required this.amount});

  factory MonthlyAmountModel.fromJson(Map<String, dynamic> json) {
    return MonthlyAmountModel(
      month: json['date:month'] ?? '',
      amount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// One `read_group` row, whichever field it was grouped by.
  ///
  /// A group whose value is `false` — expenses with no category, no
  /// department, no employee — is a real row that Odoo returns, and indexing
  /// `[1]` into it crashed the report. The amount is read through `num` too:
  /// a whole-number total arrives as an int, which cannot be assigned to a
  /// double.
  factory MonthlyAmountModel.fromGroup(
    Map<String, dynamic> row, {
    required String field,
    String noneLabel = 'None',
    bool stripBrackets = false,
  }) {
    final raw = row[field];
    String label;
    if (raw is List && raw.length >= 2) {
      label = raw[1].toString();
      if (stripBrackets) {
        label = label.replaceAll(RegExp(r'\[[^\]]*\]'), '').trim();
      }
    } else if (raw == null || raw == false) {
      label = noneLabel;
    } else {
      label = raw.toString();
    }

    return MonthlyAmountModel(
      month: label,
      amount: (row['total_amount'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
