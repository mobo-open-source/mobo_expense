import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../model/expense_attachment_model.dart';
import '../../shared/widgets/forms/mobo_field_shell.dart' show moboInputFill;
import 'open_attachment.dart';

/// The receipt on the create and edit forms, as one small container.
///
/// The file name and the cross that removes it share the heading, and a small
/// preview sits under them. The preview used to be the receipt at full width —
/// a photo taller than the phone, with the rest of the form scrolled away
/// beneath it.
class ReceiptCard extends StatefulWidget {
  const ReceiptCard({
    super.key,
    required this.attachment,
    required this.onRemove,
  });

  final ExpenseAttachmentModel attachment;

  /// Called when the cross is tapped.
  final VoidCallback onRemove;

  /// Tall enough to tell one receipt from another, short enough that the form
  /// is still mostly form.
  static const double previewHeight = 120;

  /// Identifies the cross for tests.
  static const Key removeKey = Key('receipt_remove');

  @override
  State<ReceiptCard> createState() => _ReceiptCardState();
}

class _ReceiptCardState extends State<ReceiptCard> {
  /// Decoded once, not on every build. Creating an expense rebuilds the form
  /// on every keystroke, and each rebuild used to decode the whole photo again.
  Uint8List? _image;

  @override
  void initState() {
    super.initState();
    _image = _decode(widget.attachment);
  }

  @override
  void didUpdateWidget(ReceiptCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.attachment, widget.attachment)) {
      _image = _decode(widget.attachment);
    }
  }

  /// The bytes to paint, or null when this is not an image or cannot be read —
  /// in which case the card offers to open the file instead.
  static Uint8List? _decode(ExpenseAttachmentModel attachment) {
    final encoded = attachment.datas;
    if (!attachment.isImage || encoded == null || encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white70 : Colors.black54;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : moboInputFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        // As tall as its contents, whatever it is placed in: left at the
        // default it fills a bounded parent top to bottom.
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.attachment.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: ReceiptCard.removeKey,
                tooltip: 'Remove receipt',
                onPressed: widget.onRemove,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedCancel01,
                  size: 18,
                  color: muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          _image == null ? _fileRow(muted) : _preview(context, muted),
        ],
      ),
    );
  }

  Widget _preview(BuildContext context, Color muted) {
    // Decoded at the size it is painted, not at the camera's: a phone photo is
    // several megapixels, and this shows it 120 logical pixels tall.
    final cacheHeight =
        (ReceiptCard.previewHeight * MediaQuery.devicePixelRatioOf(context))
            .round();

    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          _image!,
          height: ReceiptCard.previewHeight,
          fit: BoxFit.contain,
          cacheHeight: cacheHeight,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _fileRow(muted),
        ),
      ),
    );
  }

  /// For a PDF or anything else that is not a picture, and for a picture that
  /// would not decode: the name is already in the heading, so this only
  /// offers to open the file.
  Widget _fileRow(Color muted) {
    return InkWell(
      onTap: () => openAttachmentFile(widget.attachment),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedFile01,
              size: 20,
              color: muted,
            ),
            const SizedBox(width: 8),
            Text('Tap to open', style: TextStyle(fontSize: 12, color: muted)),
          ],
        ),
      ),
    );
  }
}
