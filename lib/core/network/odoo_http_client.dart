import 'package:http/http.dart' as http;
import 'package:odoo_rpc/odoo_rpc.dart';

import 'device_user_agent.dart';

/// An [http.Client] that sends [DeviceUserAgent.value] as `User-Agent`, so
/// Odoo's Preferences → Security → Devices list shows "Android Mozilla" /
/// "Iphone Mozilla" for this phone instead of "Unknown Unknown".
///
/// Used for every request to the Odoo server; never for third-party hosts.
class OdooHttpClient extends http.BaseClient {
  OdooHttpClient([http.Client? inner]) : _inner = inner ?? http.Client();

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.putIfAbsent('User-Agent', () => DeviceUserAgent.value);
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

/// An [OdooClient] whose requests carry the app's User-Agent.
OdooClient buildOdooClient(String url, {OdooSession? sessionId}) =>
    OdooClient(url, sessionId: sessionId, httpClient: OdooHttpClient());
