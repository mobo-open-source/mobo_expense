/// Reads a money amount typed into a form field, or null when it isn't one.
///
/// A comma is accepted as the decimal separator, as the number validators
/// already do. Validation and the value that is eventually sent used to parse
/// the text separately — the edit screen checked `12,5` with the comma
/// replaced and then sent `double.tryParse('12,5')`, which is null.
double? parseAmount(String? text) {
  final cleaned = (text ?? '').trim().replaceAll(',', '.');
  if (cleaned.isEmpty) return null;
  final value = double.tryParse(cleaned);
  if (value == null || value.isNaN || value.isInfinite) return null;
  return value;
}
