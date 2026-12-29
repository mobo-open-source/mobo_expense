import 'dart:typed_data';

import '../core/utils/odoo_binary.dart';

class ExpenseCategory {
  final int id;
  final String name;
  final String? image1920;
  final String? defaultCode;

  ExpenseCategory({
    required this.id,
    required this.name,
    this.image1920,
    this.defaultCode,
  });

  factory ExpenseCategory.fromJson(Map<String, dynamic> json) {
    return ExpenseCategory(
      id: json['id'] as int,
      name: json['name'] as String,
      image1920: OdooBinary.base64Of(json['image_1920']),
      defaultCode: json['default_code'] == false ? " " : json['default_code'],
    );
  }

  /// The image when it is one Flutter can paint (JPEG, PNG, GIF, WebP, BMP).
  Uint8List? get imageBytes => OdooBinary.rasterBytesOf(image1920);

  /// The image when the server stored it as an SVG, which Flutter cannot
  /// paint as a bitmap (see [imageBytes]).
  String? get imageSvg => OdooBinary.svgOf(image1920);

  Map<String, dynamic> toJson() {
    return {'id': id, 'name': name};
  }
}
