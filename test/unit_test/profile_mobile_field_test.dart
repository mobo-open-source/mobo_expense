import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/profile/providers/profile_provider.dart';

/// Odoo 19 removed `mobile` from `res.partner` — the partner carries only
/// `phone` there — so the app writes Work Mobile to `res.users.mobile_phone`,
/// which the `hr` module defines on 17, 18 and 19 alike as a writable related
/// to `hr.employee.mobile_phone`.
void main() {
  group('capability probe', _probeTests);
}

/// The capability probe has to work for an ordinary employee, which is why it
/// asks the model with `fields_get` rather than reading `ir.model.fields` —
/// that table grants `base.group_user` nothing at all
/// (`access_ir_model_fields_user` is 0,0,0,0 on 17, 18 and 19 alike).
void _probeTests() {
  test('nothing is hidden until the server says so', () {
    final provider = ProfileProvider();

    // Defaults: a probe that has not run, or could not run, must not hide a
    // field that is really there.
    expect(provider.hasPhoneField, isTrue);
    // The mobile answer is "unknown" (null) until the server's release or the
    // probe says otherwise — not a guess of true, which showed the row on
    // Odoo 19 — but the screen still offers the row meanwhile.
    expect(provider.hasMobileField, isNull);
    expect(provider.isProfileFieldAvailable('mobile'), isTrue);
    expect(provider.isProfileFieldAvailable('phone'), isTrue);
  });
}
