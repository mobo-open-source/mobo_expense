import 'odoo_version.dart';

/// Version-dependent field names, method names and write rules for Odoo 17 /
/// 18 / 19 / 20 (16 is still honoured where the code already did).
///
/// Every version-dependent decision belongs here. An inline `major >= 19` at a
/// call site is exactly what this class exists to stop: each member records
/// the release that changed it, so supporting a new version means reviewing
/// these rather than hunting through call sites.
class OdooCompat {
  /// Major version this instance describes, e.g. `16`.
  final int major;

  const OdooCompat(this.major);

  /// Compat table for the currently connected server.
  ///
  /// Holds no cache: [OdooVersion.major] reads the live session every call, so
  /// switching or adding an account is picked up immediately.
  static Future<OdooCompat> current() async =>
      OdooCompat(await OdooVersion.major());

  /// Odoo 19 removed `mobile` from `res.partner`, merging it into `phone`.
  bool get hasMobileField => major < 19;

  /// Whether `phone` can be written on the user's own `res.users` record.
  ///
  /// `res.users.write` bypasses access rights only when every key of the write
  /// is in `SELF_WRITEABLE_FIELDS`. Odoo 19 added `phone` to that list — its
  /// Preferences form edits `phone` on `res.users` — while 16/17/18 must write
  /// the number on `res.partner`, which needs `base.group_partner_manager`.
  bool get userPhoneIsSelfWritable => major >= 19;

  /// Fields a user may write on their own `res.users` record on this release.
  ///
  /// Anything outside this set has to be written on `res.partner`, where
  /// `base.group_user` grants read only — see [userPhoneIsSelfWritable].
  ///
  /// Odoo 20 replaced the `SELF_WRITEABLE_FIELDS` list with a per-field
  /// `user_writeable` flag. Every field below keeps it except `action_id`,
  /// which a plain user can no longer write.
  Set<String> get userSelfWritableFields => {
    'signature',
    if (major < 20) 'action_id',
    'company_id',
    'email',
    'name',
    'image_1920',
    'lang',
    'tz',
    if (userPhoneIsSelfWritable) 'phone',
  };

  /// `formatted_read_group` lives in the `web` module from 19 on, and is the
  /// only group-by call that behaves the same on 19 and 20: 19 deprecated
  /// `read_group`, and 20 gave that name a new signature that returns tuples.
  /// 17 and 18 have no `formatted_read_group` and still use `read_group`.
  bool get hasFormattedReadGroup => major >= 19;

  /// `hr.expense.refuse.wizard` has an `expense_ids` field from 19 on; 17 and
  /// 18 have `sheet_ids` instead, since they refuse a whole report.
  bool get refuseWizardHasExpenseIds => major >= 19;

  /// Odoo 20 removed the wizard's `default_get`, which on 19 copied
  /// `active_ids` onto `expense_ids`. Its targets now arrive only through
  /// `default_expense_ids`, which `hr.expense.action_refuse` puts in the action
  /// context — so a client has to ask for that action, or name the expenses
  /// itself, or the wizard refuses nothing.
  bool get refuseWizardNeedsExplicitExpenses => major >= 20;

  /// Odoo 19's `hr.expense.action_open_account_move` opens the journal entry of
  /// an employee-paid expense and the payment of a company-paid one. Odoo 20
  /// split that in two: `action_open_account_move` always opens the entry, and
  /// the new `action_open_account_payment` opens the payment.
  bool get opensPaymentSeparately => major >= 20;

  /// The `ir.attachment` field that carries a file's base64 content.
  ///
  /// Odoo 20 removed `datas`: reading it raises "Invalid field", and writing it
  /// is dropped with a warning, so an attachment is created with no content and
  /// no error. Content moved to `raw`, which accepts the same base64 text.
  /// `raw` exists on 17–19 too, but there it is the decoded bytes, so `datas`
  /// stays the right field for those.
  String get attachmentContentField => major >= 20 ? 'raw' : 'datas';

  /// Whether a write may carry `file_size`. Odoo 20 computes it from the
  /// content and drops it from a write; older releases accept it.
  bool get attachmentAcceptsFileSize => major < 20;

  /// The `ir.config_parameter` method that reads a stored string. Odoo 20
  /// replaced the single untyped `get_param` with typed getters (`get_bool`,
  /// `get_int`, `get_float`, `get_str`) and removed it, so the call that works
  /// on 16–19 raises "no such method" there. Its own web client reads
  /// `database.expiration_date` with `get_str` on 20.
  String get configParameterGetter => major >= 20 ? 'get_str' : 'get_param';

  /// True when the server is outside the range this app was built against.
  /// Calls still go through using the nearest supported behaviour.
  bool get isUntested =>
      major < OdooVersion.minSupported || major > OdooVersion.maxSupported;

  @override
  String toString() => 'OdooCompat(major: $major)';
}
