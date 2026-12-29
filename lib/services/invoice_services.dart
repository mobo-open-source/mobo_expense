import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/services/odoo_session_manager.dart';
import '../core/utils/odoo_compat.dart';

class InvoiceServices {
  ///checking is it pdf
  bool _isPdf(List<int> bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x25 &&
        /// %
        bytes[1] == 0x50 &&
        /// P
        bytes[2] == 0x44 &&
        /// D
        bytes[3] == 0x46;

    /// F
  }

  /// Fetches the invoice PDF. Returning bytes rather than a file leaves it to
  /// the caller to decide where it is saved; writing it into app-private
  /// storage here put it somewhere the user could never reach.
  Future<Uint8List> downloadInvoice(int moveId) async {
    const int maxRetry = 3;
    const timeout = Duration(minutes: 5);

    try {
      final session = await OdooSessionManager.getCurrentSession();
      final baseUrl = session!.serverUrl;
      final sessionId = session.sessionId;

      final pdfUrl =
          '$baseUrl/report/pdf/account.report_invoice_with_payments/$moveId'
          '?t=${DateTime.now().millisecondsSinceEpoch}';

      http.Response? response;

      for (int attempt = 1; attempt <= maxRetry; attempt++) {
        try {
          response = await http
              .get(
                Uri.parse(pdfUrl),
                headers: {'Cookie': 'session_id=$sessionId'},
              )
              .timeout(timeout);

          if (response.statusCode == 200 && _isPdf(response.bodyBytes)) {
            break;
          }
        } catch (e) {
          if (attempt == maxRetry) rethrow;
          await Future.delayed(Duration(seconds: 2 * attempt));
        }
      }

      // Checked again after the loop: the retries break on the first good
      // response, so reaching here without one means every attempt came back
      // as something other than a PDF — usually an Odoo error page. Writing
      // those bytes out would have produced a file that opens as garbage.
      if (response == null ||
          response.statusCode != 200 ||
          !_isPdf(response.bodyBytes)) {
        throw Exception('Failed to download invoice PDF');
      }

      return response.bodyBytes;
    } catch (e) {
      rethrow;
    }
  }

  /// The `hr.expense` method that opens what an expense was booked as.
  ///
  /// Odoo 19 answers both cases from `action_open_account_move`, choosing the
  /// journal entry or the payment by the expense's `payment_mode`. Odoo 20 only
  /// ever opens the entry from it, and the payment of a company-paid expense
  /// has its own `action_open_account_payment` — so on 20 the mode has to be
  /// read first to know which to ask.
  Future<String> _openerFor(int expenseId) async {
    final compat = await OdooCompat.current();
    if (!compat.opensPaymentSeparately) return 'action_open_account_move';

    final rows = await OdooSessionManager.callKwWithCompany({
      'model': 'hr.expense',
      'method': 'read',
      'args': [
        [expenseId],
        ['payment_mode'],
      ],
      'kwargs': {},
    });
    final mode = (rows is List && rows.isNotEmpty && rows.first is Map)
        ? (rows.first as Map)['payment_mode']
        : null;
    return mode == 'own_account'
        ? 'action_open_account_move'
        : 'action_open_account_payment';
  }

  /// get invoice
  Future<List<dynamic>?> getInvoice(int id) async {
    try {
      final action = await OdooSessionManager.callKwWithCompany({
        'model': 'hr.expense',
        'method': await _openerFor(id),
        'args': [
          [id],
        ],
        'kwargs': {},
      });

      final String resModel = action['res_model'];
      final int resId = action['res_id'];

      /// Case 1: Payment
      if (resModel == 'account.payment') {
        final result = await OdooSessionManager.callKwWithCompany({
          'model': 'account.payment',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['id', '=', resId],
            ],
            'fields': [
              'id',
              'name',
              'amount',
              'memo',
              'state',
              'date',
              'journal_id',
              'partner_id',
              'currency_id',
            ],
          },
        });

        final payments = result as List<dynamic>;

        // Resolve the payment's own currency symbol so the slip doesn't
        // fall back to a hardcoded one.
        if (payments.isNotEmpty &&
            payments[0] is Map &&
            payments[0]['currency_id'] is List) {
          try {
            final cur = await OdooSessionManager.callKwWithCompany({
              'model': 'res.currency',
              'method': 'read',
              'args': [
                [payments[0]['currency_id'][0]],
              ],
              'kwargs': {
                'fields': ['symbol'],
              },
            });
            if (cur is List && cur.isNotEmpty && cur[0]['symbol'] is String) {
              payments[0]['currency_symbol'] = cur[0]['symbol'];
            }
          } catch (_) {}
        }

        return payments;
      }

      /// Case 2: Invoice (account.move)
      final records = await OdooSessionManager.callKwWithCompany({
        'model': resModel,
        'method': 'read',
        'args': [
          [resId],
          [
            'partner_id',
            'ref',
            'state',
            'name',
            'invoice_vendor_bill_id',
            'invoice_date_due',
            'invoice_date',
            'date',
            'payment_reference',
            'partner_bank_id',
            'journal_id',
            'line_ids',
            'invoice_line_ids',
            'amount_residual',
            'amount_untaxed',
            'amount_tax',
            'amount_total',
            'currency_id',
          ],
        ],
        'kwargs': {},
      });

      return records as List<dynamic>;
    } catch (e) {
      return null;
    }
  }
}
