/// Short, unique labels for chart axes and legends.
///
/// Uses the first word of each name, but when two entries would collide
/// (two "Anita"s) it adds the next word's initial ("Anita O."), and as a last
/// resort the full name. Names that are a placeholder like "Employee 30" are
/// kept whole.
List<String> uniqueChartLabels(List<String> names) {
  String first(String n) => n.trim().split(RegExp(r'\s+')).first;

  String withInitial(String n) {
    final parts = n.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return n.trim();
    return '${parts.first} ${parts[1][0]}.';
  }

  final result = [for (final n in names) first(n)];
  for (var pass = 0; pass < 2; pass++) {
    final counts = <String, int>{};
    for (final l in result) {
      counts[l] = (counts[l] ?? 0) + 1;
    }
    for (var i = 0; i < names.length; i++) {
      if (counts[result[i]]! > 1) {
        result[i] = pass == 0 ? withInitial(names[i]) : names[i].trim();
      }
    }
  }
  return result;
}
