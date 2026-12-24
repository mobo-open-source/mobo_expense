import 'dart:convert';
import 'dart:typed_data';

/// Reads a binary field the way every supported Odoo release hands it back.
///
/// Up to Odoo 19 a `Binary`/`Image` field is read as its base64 text, or
/// `false` when empty. Odoo 20 reads the same field as a dict —
/// `{'content': <base64>, 'size': n, 'filename': 'x.png'}` — and only the
/// `load='web'` read mode (which this app does not use) leaves the content
/// out. Writing is unchanged: a base64 string is accepted on every release.
///
/// Assigning the 20 shape to a `String?` throws, and where the throw was
/// swallowed (the category list) the whole screen came back empty. Every read
/// of a binary field goes through [base64Of] so the rest of the app only ever
/// sees base64 text.
class OdooBinary {
  const OdooBinary._();

  /// The base64 text in [raw], or null when the field is empty.
  ///
  /// Accepts the three shapes a server can answer with: the string (17–19),
  /// the content dict (20), and `false`/`null` for an empty field.
  static String? base64Of(dynamic raw) {
    if (raw is String) {
      // A cache written by an older build can hold the literal text 'false'.
      return raw.isEmpty || raw == 'false' ? null : raw;
    }
    if (raw is Map) {
      final content = raw['content'];
      if (content is String && content.isNotEmpty) return content;
    }
    return null;
  }

  /// [encoded] decoded to an image Flutter can paint, or null.
  ///
  /// JPEG, PNG, GIF, WebP and BMP are painted directly. Odoo keeps an uploaded
  /// WebP as it is (`image_process` skips it), so a photo can arrive as any of
  /// them — accepting only JPEG and PNG left those showing the placeholder.
  /// An SVG is not painted by Flutter and is null here; see [svgOf].
  static Uint8List? rasterBytesOf(String? encoded) {
    final bytes = _decode(encoded);
    if (bytes == null || bytes.length < 12) return null;

    final isJpeg = bytes[0] == 0xFF && bytes[1] == 0xD8;
    final isPng =
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final isGif = bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46;
    final isBmp = bytes[0] == 0x42 && bytes[1] == 0x4D;
    // "RIFF" <size> "WEBP"
    final isWebp =
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50;

    return isJpeg || isPng || isGif || isBmp || isWebp ? bytes : null;
  }

  /// The SVG text in [encoded], or null when it holds anything else.
  ///
  /// Odoo writes a generated initials avatar into `image_1920` for a record
  /// created without a photo, and that is an SVG on 17 through 20.
  static String? svgOf(String? encoded) {
    final bytes = _decode(encoded);
    if (bytes == null) return null;
    try {
      final text = utf8.decode(bytes, allowMalformed: true).trimLeft();
      return text.startsWith('<') && text.contains('<svg') ? text : null;
    } catch (_) {
      return null;
    }
  }

  static Uint8List? _decode(String? encoded) {
    if (encoded == null || encoded.isEmpty) return null;
    try {
      var data = encoded.trim();
      // A data URI carries its base64 after the comma.
      if (data.contains(',')) data = data.split(',').last.trim();

      final padding = data.length % 4;
      if (padding != 0) data = data.padRight(data.length + (4 - padding), '=');

      final bytes = base64Decode(data);
      return bytes.length < 4 ? null : bytes;
    } catch (_) {
      return null;
    }
  }
}
