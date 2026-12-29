/// One row of a grouped expense list, in the shape `read_group` returns it —
/// see `OdooGroupReader`, which produces that shape on every Odoo version.
class ExpenseGroup {
  const ExpenseGroup({
    required this.key,
    required this.label,
    required this.count,
    required this.total,
    required this.domain,
  });

  /// Stable identity for the group, used to cache its records.
  final String key;

  /// What the section header shows: an employee's name, a status, a month.
  final String label;

  /// How many expenses are in the group — the server's own count, not the
  /// number currently loaded.
  final int count;

  /// Sum of `total_amount` across the whole group.
  final double total;

  /// The domain that selects exactly this group's records, handed back by
  /// Odoo as `__domain`, so fetching a group needs no domain rebuilding here.
  final List<dynamic> domain;

  /// Human-readable status names, since `state` groups come back as the raw
  /// key. Covers both workflows: Odoo 19's states and the report-based ones
  /// from 17/18.
  static const Map<String, String> stateLabels = {
    'draft': 'To Submit',
    'reported': 'To Report',
    'submitted': 'Submitted',
    'approved': 'Approved',
    'posted': 'Posted',
    'in_payment': 'In Payment',
    'paid': 'Paid',
    'done': 'Done',
    'refused': 'Refused',
  };

  /// `payment_mode` groups (Odoo 20's "Reimbursement" group-by) also come back
  /// as the raw key.
  static const Map<String, String> paymentModeLabels = {
    'own_account': 'Paid by Employee',
    'company_account': 'Paid by Company',
  };

  factory ExpenseGroup.fromReadGroup(
    Map<String, dynamic> row, {
    required String groupSpec,
    required String field,
  }) {
    final raw = row[groupSpec] ?? row[field];

    String key;
    String label;
    if (raw is List && raw.length >= 2) {
      // A many2one comes back as [id, display_name].
      key = raw.first.toString();
      label = raw[1].toString();
    } else if (raw == null || raw == false) {
      key = 'none';
      label = 'None';
    } else {
      key = raw.toString();
      label = switch (field) {
        'state' => stateLabels[key] ?? key,
        'payment_mode' => paymentModeLabels[key] ?? key,
        _ => key,
      };
    }

    return ExpenseGroup(
      key: key,
      label: label,
      count: (row['__count'] ?? row['${field}_count'] ?? 0) as int,
      total: ((row['total_amount'] ?? 0) as num).toDouble(),
      domain: row['__domain'] is List
          ? List<dynamic>.from(row['__domain'] as List)
          : const [],
    );
  }
}
