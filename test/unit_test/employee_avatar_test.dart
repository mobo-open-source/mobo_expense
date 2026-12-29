import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/utils/odoo_binary.dart';
import 'package:mobo_expenses/core/widgets/employee_avatar.dart';
import 'package:mobo_expenses/model/employee.dart';

/// An employee's `image_1920` is a photo, or the SVG initials avatar Odoo
/// generates when a record is created without one. The app used to accept only
/// JPEG and PNG, so every other case fell through to the placeholder.
void main() {
  String b64(List<int> bytes) => base64Encode(bytes);
  List<int> padded(List<int> head) => [...head, ...List.filled(16, 0)];

  final png = padded([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  final jpeg = padded([0xFF, 0xD8, 0xFF, 0xE0]);
  final gif = padded('GIF89a'.codeUnits);
  final bmp = padded('BM'.codeUnits);
  final webp = [
    ...'RIFF'.codeUnits,
    0,
    0,
    0,
    0,
    ...'WEBPVP8 '.codeUnits,
    ...List.filled(8, 0),
  ];

  // What `_avatar_generate_svg` writes: Odoo 20 with single quotes and a hex
  // colour, Odoo 19 with double quotes and an hsl() colour.
  const svg20 =
      "<?xml version='1.0' encoding='UTF-8' ?>"
      "<svg height='180' width='180' xmlns='http://www.w3.org/2000/svg'>"
      "<rect fill='#4EA7F2' height='180' width='180'/>"
      "<text fill='#ffffff' font-size='104' font-weight='bold' "
      "text-anchor='middle' x='90' y='124' font-family='sans-serif'>M</text>"
      '</svg>';
  const svg19 =
      '<?xml version="1.0" encoding="UTF-8" ?>'
      '<svg height="180" width="180" xmlns="http://www.w3.org/2000/svg" '
      'xmlns:xlink="http://www.w3.org/1999/xlink">'
      '<rect fill="hsl(200, 50%, 45%)" height="180" width="180"/>'
      '<text fill="#ffffff" font-size="96" text-anchor="middle" x="90" y="125" '
      'font-family="sans-serif">A</text>'
      '</svg>';

  group('OdooBinary.rasterBytesOf', () {
    test('accepts every raster format Flutter can paint', () {
      for (final bytes in [png, jpeg, gif, bmp, webp]) {
        expect(OdooBinary.rasterBytesOf(b64(bytes)), isNotNull);
      }
    });

    test('accepts a data URI', () {
      expect(
        OdooBinary.rasterBytesOf('data:image/webp;base64,${b64(webp)}'),
        isNotNull,
      );
    });

    test('refuses SVG, junk and nothing', () {
      expect(OdooBinary.rasterBytesOf(b64(utf8.encode(svg20))), isNull);
      expect(OdooBinary.rasterBytesOf(b64(List.filled(32, 7))), isNull);
      expect(OdooBinary.rasterBytesOf('not base64 !!'), isNull);
      expect(OdooBinary.rasterBytesOf(''), isNull);
      expect(OdooBinary.rasterBytesOf(null), isNull);
    });
  });

  group('OdooBinary.svgOf', () {
    test('reads the SVG and nothing else', () {
      expect(OdooBinary.svgOf(b64(utf8.encode(svg20))), svg20);
      expect(OdooBinary.svgOf(b64(utf8.encode(svg19))), svg19);
      expect(OdooBinary.svgOf(b64(png)), isNull);
      expect(OdooBinary.svgOf(null), isNull);
    });
  });

  group('GeneratedAvatar.parse', () {
    test('Odoo 20 — single quotes, hex colour', () {
      final avatar = GeneratedAvatar.parse(svg20)!;
      expect(avatar.initial, 'M');
      expect(avatar.color, const Color(0xFF4EA7F2));
    });

    test('Odoo 19 — double quotes, hsl colour', () {
      final avatar = GeneratedAvatar.parse(svg19)!;
      expect(avatar.initial, 'A');
      expect(avatar.color, HSLColor.fromAHSL(1, 200, 0.5, 0.45).toColor());
    });

    test('an escaped letter is unescaped', () {
      final avatar = GeneratedAvatar.parse(svg20.replaceAll('>M<', '>&amp;<'))!;
      expect(avatar.initial, '&');
    });

    test('anything that is not a generated avatar is null', () {
      expect(GeneratedAvatar.parse(null), isNull);
      expect(GeneratedAvatar.parse('<svg></svg>'), isNull);
    });
  });

  group('Employee', () {
    Employee employee(Object image) => Employee.fromJson({
      'id': 1,
      'name': 'Mitchell Admin',
      'work_phone': false,
      'image_1920': image,
    });

    test('paints a WebP photo, which used to fall back to the placeholder', () {
      expect(employee(b64(webp)).imageBytes, isNotNull);
      // Odoo 20 hands the same field back as a dict.
      expect(
        employee({'content': b64(webp), 'size': 20}).imageBytes,
        isNotNull,
      );
    });

    test('a generated SVG avatar is not a photo', () {
      final e = employee(b64(utf8.encode(svg20)));
      expect(e.imageBytes, isNull);
      expect(e.avatarSvg, svg20);
    });

    test('no image at all', () {
      final e = employee(false);
      expect(e.imageBytes, isNull);
      expect(e.avatarSvg, isNull);
    });
  });

  group('EmployeeAvatar', () {
    Future<void> pump(WidgetTester tester, Employee employee) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: EmployeeAvatar(employee: employee)),
          ),
        );

    testWidgets('draws the generated initial on its colour', (tester) async {
      await pump(
        tester,
        Employee.fromJson({
          'id': 1,
          'name': 'Mitchell Admin',
          'work_phone': false,
          'image_1920': b64(utf8.encode(svg20)),
        }),
      );

      expect(find.text('M'), findsOneWidget);
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundColor, const Color(0xFF4EA7F2));
    });

    testWidgets('shows the photo when there is one', (tester) async {
      // A real image: the avatar hands the bytes to Flutter's codec to paint.
      const onePixelPng =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAC'
          'hwGA60e6kgAAAABJRU5ErkJggg==';
      await pump(
        tester,
        Employee.fromJson({
          'id': 1,
          'name': 'Mitchell Admin',
          'work_phone': false,
          'image_1920': onePixelPng,
        }),
      );

      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundImage, isA<MemoryImage>());
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('falls back to the placeholder asset', (tester) async {
      await pump(
        tester,
        Employee.fromJson({
          'id': 1,
          'name': 'Mitchell Admin',
          'work_phone': false,
          'image_1920': false,
        }),
      );

      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundImage, isA<AssetImage>());
    });
  });
}
