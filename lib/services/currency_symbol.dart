import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../features/settings/providers/settings_provider.dart';
import '../core/services/odoo_session_manager.dart';

/// Looks up a `res.currency` symbol once and remembers it.
class CurrencySymbol {
  static final Map<int, String> _cache = {};

  /// [currencyId] is Odoo's many2one `[id, name]`. Falls back to the currency
  /// name, or an empty string when there is none.
  static Future<String> forMany2one(List<dynamic> currencyId) async {
    if (currencyId.length < 2 || currencyId[0] is! int) return '';
    final id = currencyId[0] as int;
    final name = currencyId[1] is String ? currencyId[1] as String : '';
    final cached = _cache[id];
    if (cached != null) return cached;
    try {
      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'res.currency',
        'method': 'read',
        'args': [
          [id],
        ],
        'kwargs': {
          'fields': ['symbol'],
        },
      });
      if (res is List && res.isNotEmpty && res[0]['symbol'] is String) {
        return _cache[id] = res[0]['symbol'] as String;
      }
    } catch (_) {}
    return name;
  }

  static final Map<int, String> _companyCache = {};

  /// Symbol of the selected company's currency — what company-currency totals
  /// (lists, dashboard, reports) are expressed in. Cached per company, so
  /// switching company picks up the right one.
  static Future<String> company() async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final companyId = session?.selectedCompanyId;
      if (companyId == null) return '';
      final cached = _companyCache[companyId];
      if (cached != null) return cached;
      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'res.company',
        'method': 'read',
        'args': [
          [companyId],
        ],
        'kwargs': {
          'fields': ['currency_id'],
        },
      });
      if (res is List && res.isNotEmpty && res[0]['currency_id'] is List) {
        final symbol = await forMany2one(res[0]['currency_id'] as List);
        if (symbol.isNotEmpty) _companyCache[companyId] = symbol;
        return symbol;
      }
    } catch (_) {}
    return '';
  }
}

/// Builds with the currency symbol to show: the one picked in Settings, else
/// [fallback] (a record's own symbol), else the selected company's currency.
/// Rebuilds when the Settings currency changes.
class CompanyCurrency extends StatelessWidget {
  final Widget Function(BuildContext context, String symbol) builder;
  final String? fallback;

  const CompanyCurrency({super.key, required this.builder, this.fallback});

  @override
  Widget build(BuildContext context) {
    final chosen = context.select<SettingsProvider, String?>(
      (s) => s.chosenCurrencySymbol,
    );
    final preset = chosen ?? ((fallback ?? '').isEmpty ? null : fallback);
    if (preset != null) return builder(context, preset);
    return FutureBuilder<String>(
      future: CurrencySymbol.company(),
      builder: (context, snap) => builder(context, snap.data ?? ''),
    );
  }
}
