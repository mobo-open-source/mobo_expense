import 'dart:typed_data';

import 'package:excel/excel.dart';

import '../../../../core/services/document_saver.dart';
import '../../../../model/montly_expense_model.dart';
import '../../../../shared/widgets/snackbars/document_save_feedback.dart';

/// helpers
CellValue _text(String v) => TextCellValue(v);
CellValue _num(num v) => DoubleCellValue(v.toDouble());

const _xlsxMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Exports a report to .xlsx, saves it to Downloads and opens it.
///
/// The save and the open are separate outcomes: a device with no spreadsheet
/// app still gets the file, and is told where it went. Previously both the
/// "nothing can open this" result and any error on the way were discarded,
/// which is why the button looked dead on some phones.
Future<void> createExcel(
  List<MonthlyAmountModel> data, {
  String reportName = 'Report',
}) async {
  final result = await DocumentSaver.save(
    bytes: _buildWorkbook(data),
    fileName: '${reportName}_${DateTime.now().millisecondsSinceEpoch}.xlsx',
    mimeType: _xlsxMimeType,
  );

  showDocumentSaveResult(result, fileType: '.xlsx', documentName: 'report');
}

Uint8List _buildWorkbook(List<MonthlyAmountModel> data) {
  final excel = Excel.createExcel();
  final Sheet sheet = excel['Sheet1'];

  /// ---------------- Header Row ----------------
  List<CellValue> header = [_text('Total')];
  for (int i = 0; i < data.length; i++) {
    header.add(_text(data[i].month));
  }
  header.add(_text('Total In Currency'));
  sheet.appendRow(header);

  /// ---------------- Grand Total Row ----------------
  List<CellValue> totalRow = [_text('Total')];
  double grandTotal = 0;

  for (int i = 0; i < data.length; i++) {
    totalRow.add(_num(data[i].amount));
    grandTotal += data[i].amount;
  }
  totalRow.add(_num(grandTotal));
  sheet.appendRow(totalRow);

  /// ---------------- Month Rows ----------------
  for (int row = 0; row < data.length; row++) {
    List<CellValue> rowData = List.generate(data.length + 2, (_) => _text(''));

    rowData[0] = _text(data[row].month);

    for (int col = 0; col < data.length; col++) {
      if (row == col) {
        rowData[col + 1] = _num(data[row].amount);
      }
    }

    rowData[data.length + 1] = _num(data[row].amount);
    sheet.appendRow(rowData);
  }

  final bytes = excel.encode();
  if (bytes == null) {
    throw StateError('The spreadsheet could not be generated');
  }
  return Uint8List.fromList(bytes);
}
