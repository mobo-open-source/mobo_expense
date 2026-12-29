import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/constants/constants.dart';
import '../../../../core/widgets/simple_card.dart';

class CategoryCardWidget extends StatelessWidget {
  final String name;
  final String defaultCode;
  final Uint8List? bytes;

  /// SVG markup, for an image the server stored as SVG.
  final String? svg;

  const CategoryCardWidget({
    super.key,
    required this.name,
    required this.defaultCode,
    required this.bytes,
    this.svg,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return simpleCardWidget(
      Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ///  Image / placeholder icon — always on the same grey tile, so a
          ///  category with a picture looks like one without.
          Container(
            height: 56,
            width: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: isDark ? Colors.grey[700] : Colors.grey.shade200,
            ),
            alignment: Alignment.center,
            child: bytes == null && svg != null
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    child: SvgPicture.string(
                      svg!,
                      fit: BoxFit.contain,
                      width: 40,
                      height: 40,
                      placeholderBuilder: (_) => _icon(),
                    ),
                  )
                : bytes != null
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(
                        bytes!,
                        fit: BoxFit.contain,
                        width: 40,
                        height: 40,
                        errorBuilder: (_, __, ___) => _icon(),
                      ),
                    ),
                  )
                : _icon(),
          ),

          const SizedBox(height: 10),

          ///  Name — a long category name ellipsises instead of pushing the
          ///  tile past its height.
          Flexible(
            child: Text(
              name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : MoboColor.redColor,
              ),
            ),
          ),

          if (defaultCode.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              defaultCode,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey : Colors.black54,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Placeholder for a category without a (usable) image: the same package
  /// icon the Category tab uses.
  Widget _icon() {
    return HugeIcon(
      icon: HugeIcons.strokeRoundedPackage,
      size: 26,
      // The brand colour in both modes (it was white in dark mode).
      color: MoboColor.redColor,
    );
  }
}
