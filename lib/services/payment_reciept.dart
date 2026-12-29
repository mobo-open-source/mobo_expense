import 'dart:typed_data';

import '../core/network/device_user_agent.dart';
import 'package:http/http.dart' as http;

class OdooPdfDownloader {
  /// Fetches the payment receipt PDF. Returns bytes so the caller can save it
  /// somewhere the user can actually find it again.
  Future<Uint8List> downloadPaymentPdf({
    required String odooUrl,
    required String sessionId,
    required int paymentId,
  }) async {
    final url = "$odooUrl/report/pdf/account.report_payment_receipt/$paymentId";

    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Cookie': 'session_id=$sessionId',
        'Accept': 'application/pdf',
        'User-Agent': DeviceUserAgent.value,
      },
    );

    if (response.statusCode != 200) {
      throw Exception("Failed to download PDF (${response.statusCode})");
    }

    return response.bodyBytes;
  }
}
