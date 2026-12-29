import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/utils/odoo_binary.dart';
import 'package:mobo_expenses/core/utils/odoo_compat.dart';
import 'package:mobo_expenses/model/categories_full.dart';
import 'package:mobo_expenses/model/employee.dart';
import 'package:mobo_expenses/model/expenseCategory.dart';
import 'package:mobo_expenses/model/expense_attachment_model.dart';
import 'package:mobo_expenses/model/user_model.dart';
import 'package:mobo_expenses/services/expense_services.dart';

/// Odoo 20 reads every binary field as `{content, size, filename?}` instead of
/// the base64 text 17–19 gave (`orm/fields_binary.py::convert_to_read`), and it
/// removed `ir.attachment.datas` for `raw`.
void main() {
  const png = 'iVBORw0KGgo=';

  group('OdooBinary.base64Of', () {
    test('reads the text 17 to 19 return', () {
      expect(OdooBinary.base64Of(png), png);
    });

    test('reads the content out of the dict Odoo 20 returns', () {
      expect(OdooBinary.base64Of({'content': png, 'size': 8}), png);
      expect(
        OdooBinary.base64Of({'content': png, 'size': 8, 'filename': 'a.png'}),
        png,
      );
    });

    test('an empty field is null on every version', () {
      expect(OdooBinary.base64Of(false), isNull);
      expect(OdooBinary.base64Of(null), isNull);
      expect(OdooBinary.base64Of(''), isNull);
      expect(OdooBinary.base64Of({'content': '', 'size': 0}), isNull);
      expect(OdooBinary.base64Of({'size': 0}), isNull);
      // Written by builds that cached the literal text of `false`.
      expect(OdooBinary.base64Of('false'), isNull);
    });
  });

  group('models read either shape', () {
    final shapes = {
      'Odoo 17-19 text': png,
      'Odoo 20 dict': {'content': png, 'size': 8},
    };

    for (final entry in shapes.entries) {
      test('category list — ${entry.key}', () {
        final category = ExpenseCategory.fromJson({
          'id': 1,
          'name': 'Travel',
          'image_1920': entry.value,
          'default_code': 'TRV',
        });
        expect(category.image1920, png);
      });

      test('category detail — ${entry.key}', () {
        final category = CategoriesFullModel.fromJson({
          'id': 1,
          'name': 'Travel',
          'default_code': 'TRV',
          'description': false,
          'lst_price': 1.0,
          'standard_price': 0.0,
          'supplier_taxes_id': [],
          'categ_id': false,
          'image_1920': entry.value,
        });
        expect(category.image1920, png);
      });

      test('employee — ${entry.key}', () {
        final employee = Employee.fromJson({
          'id': 1,
          'name': 'Ana',
          'work_phone': false,
          'image_1920': entry.value,
          'company_id': [1, 'Acme'],
        });
        expect(employee.image1920, png);
      });

      test('user — ${entry.key}', () {
        final user = UserModel.fromJson({
          'id': 1,
          'name': 'Ana',
          'image_1920': entry.value,
        });
        expect(user.image1920, png);
      });
    }

    test('an empty image is null, not a crash', () {
      expect(
        ExpenseCategory.fromJson({
          'id': 1,
          'name': 'Travel',
          'image_1920': false,
          'default_code': false,
        }).image1920,
        isNull,
      );
    });
  });

  group('attachments', () {
    test('which field carries the content', () {
      for (final major in [17, 18, 19]) {
        expect(OdooCompat(major).attachmentContentField, 'datas');
        expect(OdooCompat(major).attachmentAcceptsFileSize, isTrue);
      }
      expect(const OdooCompat(20).attachmentContentField, 'raw');
      expect(const OdooCompat(20).attachmentAcceptsFileSize, isFalse);
    });

    test('reads the content from datas or from raw', () {
      final fromDatas = ExpenseAttachmentModel.fromJson({
        'id': 1,
        'name': 'receipt.png',
        'mimetype': 'image/png',
        'datas': png,
        'file_size': 8,
      });
      expect(fromDatas.datas, png);

      final fromRaw = ExpenseAttachmentModel.fromJson({
        'id': 1,
        'name': 'receipt.png',
        'mimetype': 'image/png',
        'raw': {'content': png, 'size': 8},
        'file_size': 8,
      });
      expect(fromRaw.datas, png);
    });

    final attachment = ExpenseAttachmentModel(
      id: 0,
      name: 'receipt.png',
      mimetype: 'image/png',
      datas: png,
    );

    test('Odoo 20 is sent the content as raw, never as datas', () {
      // `datas` is dropped with a warning there: the attachment would be
      // created empty and the call would still succeed.
      final values = ExpenseServices.attachmentValues(
        const OdooCompat(20),
        attachment,
        expenseId: 5,
        withFileSize: true,
      );

      expect(values['raw'], png);
      expect(values.containsKey('datas'), isFalse);
      expect(values.containsKey('file_size'), isFalse);
      expect(values['res_model'], 'hr.expense');
      expect(values['res_id'], 5);
      expect(values['type'], 'binary');
    });

    test('17 to 19 keep sending datas, with the size on an update', () {
      for (final major in [17, 18, 19]) {
        final created = ExpenseServices.attachmentValues(
          OdooCompat(major),
          attachment,
          expenseId: 5,
        );
        expect(created['datas'], png, reason: '$major');
        expect(created.containsKey('raw'), isFalse, reason: '$major');
        expect(created.containsKey('file_size'), isFalse, reason: '$major');

        final updated = ExpenseServices.attachmentValues(
          OdooCompat(major),
          attachment,
          expenseId: 5,
          withFileSize: true,
        );
        // base64 of 'iVBORw0KGgo=' is 8 bytes.
        expect(updated['file_size'], 8, reason: '$major');
      }
    });
  });
}
