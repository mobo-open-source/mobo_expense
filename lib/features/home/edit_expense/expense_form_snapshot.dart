import 'package:flutter/foundation.dart';

import '../../../core/utils/amount.dart';
import '../../../model/expense_attachment_model.dart';

/// What the edit-expense form holds at one moment, in a form two of them can
/// be compared.
///
/// The screen takes one when it opens and one on every build. Whether
/// anything was edited is "the two differ", and whether it can be saved is
/// [isComplete] — both live here so they can be tested without a widget, and
/// so what counts as "the same" is decided once: surrounding spaces, `100` and
/// `100.0`, and the order taxes were ticked in are not edits.
@immutable
class ExpenseFormSnapshot {
  const ExpenseFormSnapshot._({
    required this.employeeId,
    required this.description,
    required this.date,
    required this.categoryId,
    required this.paidBy,
    required this.amount,
    required this.taxIds,
    required this.note,
    required this.attachment,
  });

  factory ExpenseFormSnapshot.of({
    required int? employeeId,
    required String description,
    required String date,
    required int? categoryId,
    required String paidBy,
    required String amountText,
    required Iterable<int> taxIds,
    required String note,
    required ExpenseAttachmentModel? attachment,
  }) {
    return ExpenseFormSnapshot._(
      employeeId: employeeId,
      description: description.trim(),
      date: date.trim(),
      categoryId: categoryId,
      paidBy: paidBy.trim(),
      amount: parseAmount(amountText),
      taxIds: (taxIds.toList()..sort()),
      note: note.trim(),
      attachment: attachmentSignature(attachment),
    );
  }

  final int? employeeId;
  final String description;
  final String date;
  final int? categoryId;
  final String paidBy;

  /// Null when the amount field does not hold a number.
  final double? amount;

  /// Sorted, so ticking the same taxes in another order is not a change.
  final List<int> taxIds;
  final String note;

  /// Identifies the receipt without holding its bytes: a picked file has no
  /// server id yet, so it never matches the one that was loaded.
  final String attachment;

  static String attachmentSignature(ExpenseAttachmentModel? attachment) {
    if (attachment == null) return '';
    return '${attachment.id}|${attachment.name}|${attachment.datas?.length ?? 0}';
  }

  bool get hasEmployee => employeeId != null;
  bool get hasDescription => description.isNotEmpty;
  bool get hasDate => date.isNotEmpty;
  bool get hasCategory => categoryId != null;

  /// A number above zero — the same bar creating an expense holds.
  bool get hasValidAmount => amount != null && amount! > 0;

  /// Every field the form marks required is filled in, and fit to be sent.
  bool get isComplete =>
      hasEmployee &&
      hasDescription &&
      hasDate &&
      hasCategory &&
      hasValidAmount &&
      paidBy.isNotEmpty;

  /// The same form with the employee it was loaded with, for a screen that
  /// fetches the employee after it opens.
  ExpenseFormSnapshot withEmployee(int? employeeId) {
    return ExpenseFormSnapshot._(
      employeeId: employeeId,
      description: description,
      date: date,
      categoryId: categoryId,
      paidBy: paidBy,
      amount: amount,
      taxIds: taxIds,
      note: note,
      attachment: attachment,
    );
  }

  /// The parts that are only known once the screen has finished loading: the
  /// taxes the company offers and the receipt on the server.
  ExpenseFormSnapshot withLoaded({
    required Iterable<int> taxIds,
    required ExpenseAttachmentModel? attachment,
  }) {
    return ExpenseFormSnapshot._(
      employeeId: employeeId,
      description: description,
      date: date,
      categoryId: categoryId,
      paidBy: paidBy,
      amount: amount,
      taxIds: (taxIds.toList()..sort()),
      note: note,
      attachment: attachmentSignature(attachment),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ExpenseFormSnapshot &&
      other.employeeId == employeeId &&
      other.description == description &&
      other.date == date &&
      other.categoryId == categoryId &&
      other.paidBy == paidBy &&
      other.amount == amount &&
      listEquals(other.taxIds, taxIds) &&
      other.note == note &&
      other.attachment == attachment;

  @override
  int get hashCode => Object.hash(
    employeeId,
    description,
    date,
    categoryId,
    paidBy,
    amount,
    Object.hashAll(taxIds),
    note,
    attachment,
  );
}
