import 'dart:typed_data';

import '../core/utils/odoo_binary.dart';

class Employee {
  final int id;
  final String name;
  final String? workPhone;
  final String? image1920;

  /// base64 or null
  final List<dynamic>? companyId;

  Employee({
    required this.id,
    required this.name,
    required this.workPhone,
    this.image1920,
    this.companyId,
  });

  /// The image when it is one Flutter can paint (JPEG, PNG, GIF, WebP, BMP).
  Uint8List? get imageBytes => OdooBinary.rasterBytesOf(image1920);

  /// The generated initials avatar Odoo stores when there is no photo.
  String? get avatarSvg => OdooBinary.svgOf(image1920);

  factory Employee.fromJson(Map<String, dynamic> json) {
    // A string up to Odoo 19, a `{content, size}` dict from 20 on.
    final String? image = OdooBinary.base64Of(json['image_1920']);

    return Employee(
      id: json['id'] as int,
      name: json['name'] as String,
      workPhone: json['work_phone'] == false
          ? null
          : json['work_phone'] as String?,
      image1920: image,
      companyId: json['company_id'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'work_phone': workPhone,
      'company_id': companyId,
    };
  }
}
