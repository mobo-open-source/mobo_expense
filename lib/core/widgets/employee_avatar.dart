import 'package:flutter/material.dart';

import '../../model/employee.dart';
import '../constants/constants.dart';

/// An employee's picture: their photo, else the initials avatar Odoo generated
/// for them, else the app's placeholder.
///
/// Odoo writes that generated avatar into `image_1920` as an SVG when a record
/// is created without a photo. Flutter does not paint SVG from memory, and
/// `flutter_svg` skips the `<text>` the initial is drawn with, so the avatar is
/// rebuilt from the two facts the SVG carries — its background colour and its
/// letter — instead of being left as the placeholder.
class EmployeeAvatar extends StatelessWidget {
  final Employee employee;
  final double radius;

  const EmployeeAvatar({super.key, required this.employee, this.radius = 16});

  @override
  Widget build(BuildContext context) {
    final photo = employee.imageBytes;
    if (photo != null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.grey.shade300,
        backgroundImage: MemoryImage(photo),
      );
    }

    final generated = GeneratedAvatar.parse(employee.avatarSvg);
    if (generated != null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: generated.color,
        child: Text(
          generated.initial,
          style: TextStyle(
            color: Colors.white,
            fontSize: radius * (generated.initial.length > 1 ? 0.8 : 1.0),
            fontWeight: FontWeight.w600,
            height: 1,
          ),
        ),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.grey.shade300,
      backgroundImage: AssetImage(profile),
    );
  }
}

/// The background colour and letter(s) of an avatar SVG that Odoo generated.
class GeneratedAvatar {
  final Color color;
  final String initial;

  const GeneratedAvatar(this.color, this.initial);

  /// Odoo 17–19 write `fill="hsl(..)"` with double quotes, 20 writes
  /// `fill='#RRGGBB'` with single ones; either way the first `<rect>` is the
  /// background and the `<text>` is the letter.
  static GeneratedAvatar? parse(String? svg) {
    if (svg == null) return null;

    final fill = RegExp(
      r'''<rect[^>]*\sfill\s*=\s*["']([^"']+)["']''',
    ).firstMatch(svg)?.group(1);
    final text = RegExp(r'<text[^>]*>([^<]*)</text>').firstMatch(svg)?.group(1);

    final color = fill == null ? null : _parseColor(fill.trim());
    final initial = _unescape(text?.trim() ?? '');
    if (color == null || initial.isEmpty) return null;

    return GeneratedAvatar(color, initial);
  }

  static Color? _parseColor(String value) {
    final hex = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})$').firstMatch(value);
    if (hex != null) {
      var digits = hex.group(1)!;
      if (digits.length == 3) {
        digits = digits.split('').map((c) => '$c$c').join();
      }
      return Color(0xFF000000 | int.parse(digits, radix: 16));
    }

    final hsl = RegExp(
      r'^hsl\(\s*([\d.]+)\s*,\s*([\d.]+)%\s*,\s*([\d.]+)%\s*\)$',
    ).firstMatch(value);
    if (hsl != null) {
      return HSLColor.fromAHSL(
        1,
        (double.parse(hsl.group(1)!) % 360).toDouble(),
        (double.parse(hsl.group(2)!) / 100).clamp(0.0, 1.0),
        (double.parse(hsl.group(3)!) / 100).clamp(0.0, 1.0),
      ).toColor();
    }

    return null;
  }

  static String _unescape(String text) => text
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');
}
