import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/core/widgets/receipt_card.dart';
import 'package:mobo_expenses/model/expense_attachment_model.dart';

/// A 1x1 PNG: enough to be a real picture without a fixture file.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

ExpenseAttachmentModel _image({String name = 'receipt.jpg', String? datas}) =>
    ExpenseAttachmentModel(
      id: 1,
      name: name,
      mimetype: 'image/png',
      datas: datas ?? _png,
    );

ExpenseAttachmentModel _pdf() => ExpenseAttachmentModel(
  id: 2,
  name: 'invoice.pdf',
  mimetype: 'application/pdf',
  datas: base64Encode([1, 2, 3]),
);

void main() {
  Future<void> pump(
    WidgetTester tester,
    ExpenseAttachmentModel attachment, {
    VoidCallback? onRemove,
    double width = 360,
    Brightness brightness = Brightness.light,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: ReceiptCard(
                attachment: attachment,
                onRemove: onRemove ?? () {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('the name and the cross share the heading', (tester) async {
    await pump(tester, _image(name: 'PXL_20261012.jpg'));

    final name = tester.getRect(find.text('PXL_20261012.jpg'));
    final cross = tester.getRect(find.byKey(ReceiptCard.removeKey));
    expect(find.text('PXL_20261012.jpg'), findsOneWidget);
    expect(name.center.dy, closeTo(cross.center.dy, 1), reason: 'same row');
    expect(cross.left, greaterThan(name.left), reason: 'cross at the end');
  });

  testWidgets('tapping the cross removes the receipt', (tester) async {
    var removed = 0;
    await pump(tester, _image(), onRemove: () => removed++);

    await tester.tap(find.byKey(ReceiptCard.removeKey));

    expect(removed, 1);
  });

  testWidgets('the cross is explained for a screen reader', (tester) async {
    await pump(tester, _image());

    expect(find.byTooltip('Remove receipt'), findsOneWidget);
  });

  testWidgets('the preview is small, not the receipt at full size', (
    tester,
  ) async {
    await pump(tester, _image());

    final size = tester.getSize(find.byType(Image));
    expect(size.height, ReceiptCard.previewHeight);
    expect(size.height, lessThanOrEqualTo(120));
  });

  testWidgets('the whole card is a small container, not a screenful', (
    tester,
  ) async {
    await pump(tester, _image());

    final card = tester.getSize(find.byType(ReceiptCard));
    expect(card.height, lessThan(200));
  });

  testWidgets('a long file name is cut short instead of overflowing', (
    tester,
  ) async {
    await pump(
      tester,
      _image(name: 'a_very_long_file_name_${'x' * 80}.jpg'),
      width: 220,
    );

    expect(tester.takeException(), isNull);
    // The cross is still on screen at the end of the row.
    final cross = tester.getRect(find.byKey(ReceiptCard.removeKey));
    expect(
      cross.right,
      lessThanOrEqualTo(tester.getRect(find.byType(ReceiptCard)).right),
    );
  });

  testWidgets('a PDF shows its name and offers to open it, with no preview', (
    tester,
  ) async {
    await pump(tester, _pdf());

    expect(find.text('invoice.pdf'), findsOneWidget);
    expect(find.text('Tap to open'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.byKey(ReceiptCard.removeKey), findsOneWidget);
  });

  testWidgets('a picture that will not decode falls back, without throwing', (
    tester,
  ) async {
    await pump(tester, _image(datas: 'this is not base64!!'));

    expect(tester.takeException(), isNull);
    expect(find.text('Tap to open'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('an image with no content falls back too', (tester) async {
    await pump(
      tester,
      ExpenseAttachmentModel(id: 3, name: 'empty.png', mimetype: 'image/png'),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Tap to open'), findsOneWidget);
  });

  testWidgets('is decoded once, not on every rebuild of the form', (
    tester,
  ) async {
    final attachment = _image();
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return ReceiptCard(attachment: attachment, onRemove: () {});
            },
          ),
        ),
      ),
    );

    Object bytesOf() {
      final provider = tester.widget<Image>(find.byType(Image)).image;
      return ((provider as ResizeImage).imageProvider as MemoryImage).bytes;
    }

    final first = bytesOf();
    // Every keystroke in the create form does this.
    for (var i = 0; i < 3; i++) {
      rebuild(() {});
      await tester.pump();
    }

    expect(identical(bytesOf(), first), isTrue);
  });

  testWidgets('a different receipt is decoded afresh', (tester) async {
    var attachment = _image(name: 'one.png');
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return ReceiptCard(attachment: attachment, onRemove: () {});
            },
          ),
        ),
      ),
    );
    final first =
        ((tester.widget<Image>(find.byType(Image)).image as ResizeImage)
                    .imageProvider
                as MemoryImage)
            .bytes;

    rebuild(() => attachment = _image(name: 'two.png'));
    await tester.pump();

    final second =
        ((tester.widget<Image>(find.byType(Image)).image as ResizeImage)
                    .imageProvider
                as MemoryImage)
            .bytes;
    expect(find.text('two.png'), findsOneWidget);
    expect(identical(second, first), isFalse);
  });

  testWidgets('reads in the dark theme', (tester) async {
    await pump(tester, _image(), brightness: Brightness.dark);

    expect(tester.takeException(), isNull);
    expect(find.byKey(ReceiptCard.removeKey), findsOneWidget);
  });
}
