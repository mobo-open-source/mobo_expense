import '../utils/odoo_compat.dart';
import 'odoo_session_manager.dart';

/// Reads grouped sums from `hr.expense` through whichever group-by API the
/// connected server still answers, and hands back one shape on every version.
///
/// The ORM's group-by entry point was rewritten twice:
///
/// * **17 and 18** — `read_group(domain, fields, groupby, lazy=...)`, returning
///   dicts keyed by the group spec and the summed field, with `__count` and
///   `__domain`.
/// * **19** — that same `read_group`, now deprecated, plus
///   `formatted_read_group(domain, groupby, aggregates)` in the `web` module.
/// * **20** — `read_group` was *replaced*: it now takes `(domain, groupby,
///   aggregates, ...)` and returns bare tuples, so the old call fails outright.
///   `formatted_read_group` is unchanged from 19.
///
/// `formatted_read_group` is therefore the one call that behaves identically on
/// 19 and 20, and `read_group` the only one 17 and 18 have. Callers describe
/// *what* to group and sum; this class picks the call and translates the answer
/// back into the `read_group` row shape the report and list code already
/// consumes.
class OdooGroupReader {
  const OdooGroupReader._();

  /// Groups [model] by [groupBy] and sums each field in [sums].
  ///
  /// Every returned row carries:
  ///
  /// * one entry per [groupBy] spec — a many2one as `[id, name]`, a date
  ///   granularity (`date:month`) as its display label, anything else as the
  ///   raw value, and `false` for the "none" group;
  /// * one entry per [sums] field holding the sum;
  /// * `__count`, the number of records in the group;
  /// * `__domain`, the full domain (the query's plus the group's) selecting
  ///   exactly that group's records.
  static Future<List<Map<String, dynamic>>> read({
    String model = 'hr.expense',
    required List<dynamic> domain,
    required List<String> groupBy,
    required List<String> sums,
    Map<String, dynamic>? context,
  }) async {
    final compat = await OdooCompat.current();

    final kwargs = <String, dynamic>{
      if (context != null && context.isNotEmpty) 'context': context,
    };

    final dynamic result;
    if (compat.hasFormattedReadGroup) {
      result = await OdooSessionManager.callKwWithCompany({
        'model': model,
        'method': 'formatted_read_group',
        'args': [
          domain,
          groupBy,
          ['__count', for (final field in sums) '$field:sum'],
        ],
        'kwargs': kwargs,
      });
    } else {
      result = await OdooSessionManager.callKwWithCompany({
        'model': model,
        'method': 'read_group',
        'args': [
          domain,
          [for (final field in sums) '$field:sum'],
          groupBy,
        ],
        // Not lazy: with several group specs the lazy form groups by the first
        // alone and nests the rest, which no caller here wants.
        'kwargs': {...kwargs, 'lazy': false},
      });
    }

    return [
      for (final row in result as List)
        compat.hasFormattedReadGroup
            ? fromFormatted(
                Map<String, dynamic>.from(row as Map),
                domain: domain,
                groupBy: groupBy,
                sums: sums,
              )
            : Map<String, dynamic>.from(row as Map),
    ];
  }

  /// Translates one `formatted_read_group` row into the `read_group` shape.
  ///
  /// Public and pure so the translation can be tested without a server.
  static Map<String, dynamic> fromFormatted(
    Map<String, dynamic> row, {
    required List<dynamic> domain,
    required List<String> groupBy,
    required List<String> sums,
  }) {
    final out = <String, dynamic>{};

    for (final spec in groupBy) {
      var value = row[spec];
      // A date granularity comes back as `[start, label]`, where `read_group`
      // gave only the label. A many2one is `[id, name]` too, but never carries
      // a granularity, so the colon is what tells them apart.
      if (spec.contains(':') && value is List && value.length >= 2) {
        value = value[1];
      }
      // Some servers describe a many2one as `{id, display_name}`.
      if (value is Map && value['id'] != null) {
        final name = value['display_name'] ?? value['name'];
        value = name == null ? value['id'] : [value['id'], name];
      }
      out[spec] = value ?? false;
    }

    for (final field in sums) {
      // An aggregate over no values arrives as `false`, not null.
      final sum = row['$field:sum'];
      out[field] = sum is num ? sum : 0;
    }

    out['__count'] = row['__count'] ?? 0;

    final extra = row['__extra_domain'];
    out['__domain'] = [...domain, if (extra is List) ...extra];

    return out;
  }
}
