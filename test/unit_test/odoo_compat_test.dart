import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/utils/odoo_compat.dart';
import 'package:mobo_expenses/core/utils/odoo_version.dart';

/// One row per Odoo-version decision. Each expectation records the release that
/// changed it, so adding a release means reviewing this table.
void main() {
  test('Odoo 20 is inside the supported range', () {
    expect(OdooVersion.maxSupported, 20);
    expect(const OdooCompat(20).isUntested, isFalse);
    expect(const OdooCompat(17).isUntested, isFalse);
    expect(const OdooCompat(21).isUntested, isTrue);
  });

  test('"20.0" and Odoo Online spellings resolve to 20', () {
    expect(OdooVersion.majorOf('20.0'), 20);
    expect(OdooVersion.majorOf('20.0+e'), 20);
    expect(OdooVersion.majorOf([20, 0, 0, 'final', 0, '']), 20);
    expect(OdooVersion.isAtLeast('20.0', 19), isTrue);
    expect(OdooVersion.isAtLeast('19.0', 20), isFalse);
  });

  group('refuse wizard', () {
    test('only 19 and 20 name the expense; 17 and 18 refuse a report', () {
      for (final major in [17, 18]) {
        expect(OdooCompat(major).refuseWizardHasExpenseIds, isFalse);
      }
      for (final major in [19, 20]) {
        expect(OdooCompat(major).refuseWizardHasExpenseIds, isTrue);
      }
    });

    test('only 20 has lost the active_ids default and must be told', () {
      for (final major in [17, 18, 19]) {
        expect(OdooCompat(major).refuseWizardNeedsExplicitExpenses, isFalse);
      }
      expect(const OdooCompat(20).refuseWizardNeedsExplicitExpenses, isTrue);
    });
  });

  test('only 20 reads a config parameter with get_str; get_param is gone', () {
    for (final major in [16, 17, 18, 19]) {
      expect(OdooCompat(major).configParameterGetter, 'get_param');
    }
    expect(const OdooCompat(20).configParameterGetter, 'get_str');
  });

  test('only 20 opens a company-paid payment through its own method', () {
    for (final major in [17, 18, 19]) {
      expect(OdooCompat(major).opensPaymentSeparately, isFalse);
    }
    expect(const OdooCompat(20).opensPaymentSeparately, isTrue);
  });

  group('res.users self-writable fields', () {
    test('action_id is writable up to 19 and not on 20', () {
      for (final major in [17, 18, 19]) {
        expect(
          OdooCompat(major).userSelfWritableFields,
          contains('action_id'),
          reason: '$major',
        );
      }
      expect(
        const OdooCompat(20).userSelfWritableFields,
        isNot(contains('action_id')),
      );
    });

    test('everything the profile writes stays writable on 20', () {
      expect(
        const OdooCompat(20).userSelfWritableFields,
        containsAll(['name', 'email', 'lang', 'tz', 'image_1920', 'phone']),
      );
    });

    test('phone is still written on the partner before 19', () {
      expect(
        const OdooCompat(18).userSelfWritableFields,
        isNot(contains('phone')),
      );
      expect(const OdooCompat(18).hasMobileField, isTrue);
      expect(const OdooCompat(20).hasMobileField, isFalse);
    });
  });
}
