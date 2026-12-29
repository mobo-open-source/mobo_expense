import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/utils/odoo_version.dart';

void main() {
  group('OdooVersion.majorOf', () {
    test('reads every shape Odoo reports a version in', () {
      // `server_version_info[0]`, which is what a password login saves.
      expect(OdooVersion.majorOf(19), 19);
      expect(OdooVersion.majorOf('19'), 19);
      // `server_version`, which is what session_info and the TOTP login use.
      expect(OdooVersion.majorOf('19.0'), 19);
      expect(OdooVersion.majorOf('18.0+e'), 18);
      // Odoo Online.
      expect(OdooVersion.majorOf('saas~18.4'), 18);
      expect(OdooVersion.majorOf('saas~17.2+e'), 17);
      // The raw `server_version_info` list.
      expect(OdooVersion.majorOf([19, 0, 0, 'final', 0, '']), 19);
    });

    test('treats an absent version as unknown rather than as a version', () {
      expect(OdooVersion.majorOf(null), isNull);
      expect(OdooVersion.majorOf(''), isNull);
      expect(OdooVersion.majorOf(false), isNull);
      // Written by builds that persisted `version.toString()` on a null.
      expect(OdooVersion.majorOf('null'), isNull);
    });
  });

  test('normalize reduces every spelling of a server to one value', () {
    expect(OdooVersion.normalize('19.0'), '19');
    expect(OdooVersion.normalize(19), '19');
    expect(OdooVersion.normalize('saas~18.4+e'), '18');
    expect(OdooVersion.normalize(null), '');
  });

  group('comparisons', () {
    test('answer on the major, not on how the version was spelled', () {
      expect(OdooVersion.isAtLeast('19.0', 19), isTrue);
      expect(OdooVersion.isAtLeast('19', 19), isTrue);
      expect(OdooVersion.isAtLeast('saas~18.4', 19), isFalse);
      expect(OdooVersion.isBelow('18.0+e', 19), isTrue);
      expect(OdooVersion.isBelow('saas~17.2', 19), isTrue);
      expect(OdooVersion.isExactly('17.0', 17), isTrue);
      expect(OdooVersion.isExactly('18.0', 17), isFalse);
    });

    test('an unknown version takes neither branch', () {
      expect(OdooVersion.isAtLeast(null, 19), isFalse);
      expect(OdooVersion.isBelow(null, 19), isFalse);
      expect(OdooVersion.isExactly('', 19), isFalse);
    });
  });
}
