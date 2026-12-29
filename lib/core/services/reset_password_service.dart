import 'package:http/http.dart' as http;

/// Requests a password reset email through Odoo's standard
/// `/web/reset_password` controller (auth_signup), which is the same flow in
/// Odoo 17, 18, 19 and 20.
///
/// The result is derived from what the server actually answers: Odoo renders
/// either a success alert ("password reset instructions sent...") or an error
/// alert (unknown login, mail server failure...). A response that shows
/// neither is reported as a failure, never as "mail sent".
class ResetPasswordService {
  static const String _userAgent =
      'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Mobile Safari/537.36';

  static Future<Map<String, dynamic>> sendResetPasswordEmail({
    required String serverUrl,
    required String database,
    required String login,
  }) async {
    try {
      var baseUrl = serverUrl.trim();
      if (!baseUrl.startsWith('http://') && !baseUrl.startsWith('https://')) {
        baseUrl = 'https://$baseUrl';
      }
      while (baseUrl.endsWith('/')) {
        baseUrl = baseUrl.substring(0, baseUrl.length - 1);
      }

      final dbQuery = database.isNotEmpty
          ? '?db=${Uri.encodeQueryComponent(database)}'
          : '';
      final resetUrl = '$baseUrl/web/reset_password$dbQuery';
      final cookies = <String, String>{};

      // On a multi-database server, `/web/reset_password` is a db-bound route:
      // without a database attached to the session Odoo answers 404, and the
      // `?db=` query is ignored for that route. Bind the database to the
      // session cookie through `/web/login?db=` first.
      // Do NOT use the `X-Odoo-Database` header here: Odoo does not persist a
      // session for header-selected databases, so the CSRF token of the form
      // would not match on POST and the server answers 400.
      if (database.isNotEmpty) {
        await _send('GET', '$baseUrl/web/login$dbQuery', cookies);
      }

      final formResponse = await _send('GET', resetUrl, cookies);
      if (formResponse.statusCode == 404) {
        return _failure(
          'Password reset is not enabled on this server. Please contact your administrator.',
        );
      }
      if (formResponse.statusCode != 200) {
        return _failure(
          'Unable to load the reset form (status ${formResponse.statusCode}). Please try again later.',
        );
      }
      if (_detectRecaptcha(formResponse.body)) {
        return _failure(
          'Unable to reset automatically due to server security (reCAPTCHA). Please contact your administrator.',
        );
      }

      final formData = _extractHiddenInputs(formResponse.body);
      formData['login'] = login;
      if (database.isNotEmpty) formData['db'] = database;
      formData.putIfAbsent('redirect', () => '');

      final postResponse = await _send(
        'POST',
        resetUrl,
        cookies,
        referer: resetUrl,
        form: formData,
      );

      if (postResponse.statusCode == 200) {
        final success = _extractAlert(postResponse.body, 'alert-success');
        if (success != null) {
          return {
            'success': true,
            'message':
                'Password reset email sent successfully. Please check your email (and spam folder) for reset instructions.',
          };
        }
        final error = _extractAlert(postResponse.body, 'alert-danger');
        if (error != null) {
          return _failure(error);
        }
        return _failure(
          'The server did not confirm that the email was sent. Please verify the email address and try again.',
        );
      }

      if (postResponse.statusCode >= 300 && postResponse.statusCode < 400) {
        return _failure(
          'The server redirected the request without sending the email. Please check the database name and try again.',
        );
      }

      if (postResponse.statusCode == 400 || postResponse.statusCode == 403) {
        return _failure(
          'The server rejected the request. Please verify the database and email address and try again.',
        );
      }

      return _failure(
        'Failed to send reset email. Server returned status: ${postResponse.statusCode}',
      );
    } catch (e) {
      final text = e.toString();
      if (text.contains('TimeoutException')) {
        return _failure(
          'Request timeout. Please check your internet connection and try again.',
        );
      }
      if (text.contains('SocketException') ||
          text.contains('ClientException')) {
        return _failure(
          'Network error. Please check your internet connection.',
        );
      }
      return _failure('An error occurred: $text');
    }
  }

  static bool isValidEmail(String email) {
    return RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    ).hasMatch(email);
  }

  static Map<String, dynamic> _failure(String message) => {
    'success': false,
    'message': message,
  };

  /// Sends a request, following redirects manually so the session cookie is
  /// kept. A POST response is returned as-is (never followed), because a
  /// redirect after the POST means Odoo did not render the result.
  static Future<http.Response> _send(
    String method,
    String url,
    Map<String, String> cookies, {
    String? referer,
    Map<String, String>? form,
  }) async {
    var currentUrl = url;
    for (var hop = 0; hop < 5; hop++) {
      final request = http.Request(method, Uri.parse(currentUrl))
        ..followRedirects = false
        ..headers['User-Agent'] = _userAgent
        ..headers['Accept'] = 'text/html,application/xhtml+xml,*/*;q=0.8';
      if (cookies.isNotEmpty) {
        request.headers['Cookie'] = cookies.entries
            .map((e) => '${e.key}=${e.value}')
            .join('; ');
      }
      if (referer != null) request.headers['Referer'] = referer;
      if (form != null) {
        request.headers['Content-Type'] = 'application/x-www-form-urlencoded';
        request.headers['Origin'] = Uri.parse(url).origin;
        request.bodyFields = form;
      }

      final client = http.Client();
      final http.Response response;
      try {
        final streamed = await client
            .send(request)
            .timeout(const Duration(seconds: 30));
        response = await http.Response.fromStream(streamed);
      } finally {
        client.close();
      }

      final setCookie = response.headers['set-cookie'];
      if (setCookie != null) cookies.addAll(_parseCookies(setCookie));

      final location = response.headers['location'];
      if (method != 'GET' ||
          response.statusCode < 300 ||
          response.statusCode >= 400 ||
          location == null) {
        return response;
      }
      currentUrl = Uri.parse(currentUrl).resolve(location).toString();
    }
    throw http.ClientException('Too many redirects', Uri.parse(url));
  }

  /// Collects the form's hidden inputs (csrf_token, redirect, token...),
  /// regardless of attribute order.
  static Map<String, String> _extractHiddenInputs(String html) {
    final data = <String, String>{};
    for (final tag in RegExp(
      r'<input\b[^>]*>',
      caseSensitive: false,
    ).allMatches(html)) {
      final input = tag.group(0)!;
      final type = _attr(input, 'type');
      final name = _attr(input, 'name');
      if (type?.toLowerCase() == 'hidden' && name != null && name.isNotEmpty) {
        data[name] = _decodeEntities(_attr(input, 'value') ?? '');
      }
    }
    if (!data.containsKey('csrf_token')) {
      final meta = RegExp(
        r'''csrf_token["']?\s*[:=]\s*["']([^"']+)["']''',
      ).firstMatch(html);
      if (meta != null) data['csrf_token'] = meta.group(1)!;
    }
    return data;
  }

  static String? _attr(String tag, String name) {
    final match = RegExp(
      '\\b$name\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')',
      caseSensitive: false,
    ).firstMatch(tag);
    return match?.group(1) ?? match?.group(2);
  }

  /// Returns the visible text of the first element carrying [cssClass], or
  /// null when the page has no such alert.
  static String? _extractAlert(String html, String cssClass) {
    final match = RegExp(
      '<(p|div|span)\\b[^>]*class\\s*=\\s*["\'][^"\']*\\b$cssClass\\b[^"\']*["\'][^>]*>(.*?)</\\1>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    if (match == null) return null;
    final text = _decodeEntities(
      match.group(2)!.replaceAll(RegExp(r'<[^>]*>'), ' '),
    ).replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.isEmpty ? null : text;
  }

  static String _decodeEntities(String text) => text
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'");

  static bool _detectRecaptcha(String html) {
    final body = html.toLowerCase();
    return body.contains('g-recaptcha') ||
        body.contains('grecaptcha') ||
        body.contains('data-sitekey');
  }

  static Map<String, String> _parseCookies(String cookieHeader) {
    final cookies = <String, String>{};
    final cookiePattern = RegExp(
      r'(?:(?<=^)|(?<=,\s))([^=;,\s]+)=([^;\r\n,]+)',
    );
    for (final match in cookiePattern.allMatches(cookieHeader)) {
      final name = match.group(1);
      final value = match.group(2);
      if (name != null && value != null) {
        cookies[name.trim()] = value.trim();
      }
    }
    return cookies;
  }
}
