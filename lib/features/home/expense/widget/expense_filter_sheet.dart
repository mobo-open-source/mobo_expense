import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/constants.dart';
import '../../../../provider/common_provider.dart';
import '../helper/expense_search_catalog.dart';
import '../../../../shared/widgets/pickers/mobo_date_picker.dart';

// Design tokens shared with the mobo events app's filter sheet.
const Color _accent = MoboColor.redColor;
const Color _ink = Color(0xFF101010);
const Color _darkSurface = Color(0xFF1E1E1E);
const double _sheetInset = 16;
const double _radiusSm = 8;
const double _radiusControl = 10;
const double _radiusMd = 12;
const double _radiusLg = 16;

/// Light brand wash (primary at 8%) over white — the resting chip fill.
final Color _tintSolid = Color.alphaBlend(
  const Color(0x14C03355),
  Colors.white,
);
final Color _darkOptionFill = Colors.grey[700]!;
final Color _darkOptionBorder = Colors.grey[600]!;
final Color _darkActiveFill = Color.alphaBlend(
  _accent.withValues(alpha: 0.3),
  _darkSurface,
);
final Color _darkActiveBorder = _accent.withValues(alpha: 0.6);
final Color _darkActiveText = HSLColor.fromColor(
  _accent,
).withLightness(0.62).toColor();

/// The expense list's search panel: Odoo's own filters on one tab, its Group
/// By options on the other.
///
/// Both lists come from `hr_expense_view_search` in the connected server's
/// version, so a 17 or 18 server offers "To Report" and a 19 one offers "Paid
/// by Company" — whichever that server actually understands.
class ExpenseFilterSheet extends StatefulWidget {
  const ExpenseFilterSheet({
    super.key,
    required this.isAdmin,
    required this.isApprover,
    required this.odooMajor,
    required this.groupByField,
    required this.onApply,
    required this.onClearAll,
  });

  /// Only an administrator filters by employee. Everyone else sees their own
  /// expenses, so the picker would be a control that cannot change what they
  /// see.
  final bool isAdmin;

  /// Gates "My Team", exactly as Odoo gates it behind the Team Approver group.
  final bool isApprover;

  final int? odooMajor;

  /// The grouping in force, so reopening the sheet shows what is applied.
  final String? groupByField;

  /// Called with the grouping to apply, which is null for a flat list.
  final void Function(String? groupBy) onApply;
  final VoidCallback onClearAll;

  @override
  State<ExpenseFilterSheet> createState() => _ExpenseFilterSheetState();
}

class _ExpenseFilterSheetState extends State<ExpenseFilterSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 2,
    vsync: this,
  )..addListener(_onTabChanged);

  /// Held locally until Apply: changing the grouping re-fetches the whole
  /// list, so it should not happen while the user is still choosing.
  late String? _groupBy = widget.groupByField;

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  /// Only the selected tab is built, so the sheet can size itself to that
  /// tab's content. A `TabBarView` needs a bounded height, which is what
  /// forced the fixed 70% and left a dead gap above the buttons on the
  /// shorter tab.
  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final keyboard = MediaQuery.of(context).viewInsets.bottom;

    // Lifted by the keyboard so both buttons stay reachable.
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? _darkSurface : Colors.grey[50],
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(_radiusLg),
          ),
        ),
        // One side inset for everything in the sheet — title, tabs, chips,
        // headings, Group By rows and footer all start on the same line.
        padding: const EdgeInsets.symmetric(horizontal: _sheetInset),
        child: SafeArea(
          top: false,
          // Fills the 85% height the sheet is given, like the mobo Events
          // filter sheet: header and footer stay pinned and the body scrolls
          // between them, so the sheet no longer grows and shrinks as active
          // filters come and go or as the Group By tab swaps in.
          child: Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(isDark),
              Expanded(
                child: SingleChildScrollView(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    // AnimatedSwitcher centres its child in a Stack, so a tab
                    // narrower than the sheet floated in the middle. Left-align
                    // instead, so every section starts on the side inset.
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topLeft,
                      children: [...previous, if (current != null) current],
                    ),
                    child: _tabController.index == 0
                        ? KeyedSubtree(
                            key: const ValueKey('filter'),
                            child: _FilterTab(
                              isAdmin: widget.isAdmin,
                              isApprover: widget.isApprover,
                              odooMajor: widget.odooMajor,
                            ),
                          )
                        : KeyedSubtree(
                            key: const ValueKey('groupBy'),
                            child: _GroupByTab(
                              odooMajor: widget.odooMajor,
                              isAdmin: widget.isAdmin,
                              selected: _groupBy,
                              onSelected: (field) =>
                                  setState(() => _groupBy = field),
                            ),
                          ),
                  ),
                ),
              ),
              _buildActions(isDark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    final ink = isDark ? Colors.white : _ink;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DragHandle(isDark: isDark),
        Row(
          children: [
            Expanded(
              child: Text(
                'Filter & Group By',
                key: const Key('filter_bottom_sheet_title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: HugeIcon(icon: HugeIcons.strokeRoundedCancel01, color: ink),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildTabBar(isDark),
      ],
    );
  }

  Widget _buildTabBar(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.grey[100],
        borderRadius: BorderRadius.circular(_radiusMd),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: _accent,
          borderRadius: BorderRadius.circular(_radiusControl),
        ),
        indicatorPadding: const EdgeInsets.all(4),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        labelColor: Colors.white,
        unselectedLabelColor: isDark ? Colors.grey[400] : Colors.grey[600],
        // Manrope set explicitly so the tabs match the title above them.
        labelStyle: GoogleFonts.manrope(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: GoogleFonts.manrope(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        tabs: const [
          Tab(height: 48, text: 'Filter'),
          Tab(height: 48, text: 'Group By'),
        ],
      ),
    );
  }

  Widget _buildActions(bool isDark) {
    final label = GoogleFonts.manrope(
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(_radiusMd),
    );
    const size = Size(0, 48);
    const padding = EdgeInsets.symmetric(horizontal: 20);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(
          height: 1,
          thickness: 1,
          color: isDark ? Colors.grey[800] : Colors.grey.shade200,
        ),
        // Two-button footer: 48 tall, 16 above and below.
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('filter_cancel'),
                  onPressed: () {
                    setState(() => _groupBy = null);
                    widget.onClearAll();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _accent,
                    backgroundColor: Colors.transparent,
                    minimumSize: size,
                    padding: padding,
                    side: const BorderSide(color: _accent, width: 1.5),
                    shape: shape,
                    textStyle: label,
                  ),
                  child: const Text('Clear All', textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  key: const Key('filter_apply'),
                  onPressed: () => widget.onApply(_groupBy),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    minimumSize: size,
                    padding: padding,
                    shape: shape,
                    textStyle: label,
                  ),
                  child: const Text('Apply', textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// The grab bar a modal sheet is dragged by.
class _DragHandle extends StatelessWidget {
  const _DragHandle({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin: const EdgeInsets.only(top: 12, bottom: 8),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[700] : Colors.grey.shade300,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Odoo's filters and the date range.
///
/// The employee and category pickers moved out: both are offered as Group By
/// options, and narrowing by one there says the same thing while also showing
/// what else is in the list.
class _FilterTab extends StatelessWidget {
  const _FilterTab({
    required this.isAdmin,
    required this.isApprover,
    required this.odooMajor,
  });

  final bool isAdmin;
  final bool isApprover;
  final int? odooMajor;

  @override
  Widget build(BuildContext context) {
    final filters = ExpenseSearchCatalog.filters(
      odooMajor: odooMajor,
      isApprover: isApprover,
      isAdmin: isAdmin,
    );
    final sectionLabels = ExpenseSearchCatalog.sectionLabels(
      odooMajor: odooMajor,
    );

    // Odoo's separators, kept because they are what decides whether two
    // filters widen the list or narrow it.
    final sections = <int, List<ExpenseFilter>>{};
    for (final filter in filters) {
      sections.putIfAbsent(filter.section, () => []).add(filter);
    }
    final sectionKeys = sections.keys.toList()..sort();

    return Consumer<CommonProvider>(
      builder: (context, provider, child) {
        // Ticked filters, in the catalog's own order rather than tap order —
        // a row that reshuffles itself as you tap is hard to aim at.
        final active = filters
            .where((f) => provider.selectedFilterIds.contains(f.id))
            .toList();

        // The first heading in the tab sits closer to the tabs.
        var first = true;
        double nextTop() {
          final top = first ? 16.0 : 24.0;
          first = false;
          return top;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (filters.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('No filters for this list')),
              ),
            // What is on, before what could be — so the user can see and
            // undo their selection without hunting for the lit chips among
            // the rest.
            if (active.isNotEmpty) ...[
              _SectionLabel('Active Filters', color: _accent, top: nextTop()),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final filter in active)
                    _ActiveFilterChip(
                      label: filter.label,
                      onRemove: () => provider.toggleFilter(filter.id),
                    ),
                ],
              ),
            ],
            for (final key in sectionKeys) ...[
              if (sectionLabels[key] != null)
                _SectionLabel(sectionLabels[key]!, top: nextTop()),
              if (sectionLabels[key] == null && !first)
                const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final filter in sections[key]!)
                    _FilterChip(
                      label: filter.label,
                      selected: provider.selectedFilterIds.contains(filter.id),
                      onTap: () => provider.toggleFilter(filter.id),
                    ),
                ],
              ),
            ],
            _SectionLabel('Expense Date', top: nextTop()),
            Row(
              children: [
                Expanded(
                  child: _DateButton(
                    key: const Key('filter_date_from'),
                    label: 'Start Date',
                    controller: provider.fromDateController,
                    onPicked: (value) =>
                        provider.changeDate(provider.fromDateController, value),
                    clearKey: const Key('filter_date_from_clear'),
                    // Setting the date to nothing is what clearing means.
                    onCleared: () =>
                        provider.changeDate(provider.fromDateController, ''),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _DateButton(
                    key: const Key('filter_date_to'),
                    label: 'End Date',
                    controller: provider.toDateController,
                    onPicked: (value) =>
                        provider.changeDate(provider.toDateController, value),
                    clearKey: const Key('filter_date_to_clear'),
                    onCleared: () =>
                        provider.changeDate(provider.toDateController, ''),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }
}

/// The group-by options, one radio row each, with "None" for a flat list.
class _GroupByTab extends StatelessWidget {
  const _GroupByTab({
    required this.odooMajor,
    required this.isAdmin,
    required this.selected,
    required this.onSelected,
  });

  final int? odooMajor;
  final bool isAdmin;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final options = ExpenseSearchCatalog.groupBys(
      odooMajor: odooMajor,
      isAdmin: isAdmin,
    );

    final divider = isDark ? Colors.grey[700] : Colors.grey[300];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          'Group by',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.grey[200] : Colors.grey[800],
          ),
        ),
        const SizedBox(height: 20),
        _GroupOption(
          key: const Key('group_by_none'),
          title: 'None',
          description: 'Show every record in one list',
          selected: selected == null,
          onTap: () => onSelected(null),
        ),
        // A rule under None alone: it is the absence of grouping, not one of
        // the fields to group on.
        const SizedBox(height: 10),
        Divider(height: 1, thickness: 1, color: divider),
        const SizedBox(height: 10),
        for (final option in options)
          _GroupOption(
            key: Key('group_by_${option.field}'),
            title: option.label,
            description: option.description,
            selected: selected == option.field,
            onTap: () => onSelected(option.field),
          ),
        const SizedBox(height: 20),
      ],
    );
  }
}

/// A group-by choice: a radio, a title and a line saying what it does.
class _GroupOption extends StatelessWidget {
  const _GroupOption({
    super.key,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          // The whole row is the target, not just the radio — a 20px circle is
          // an unkind thing to ask a thumb to hit.
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              _Radio(selected: selected),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The same colour and weight whether or not it is picked.
                    // The radio says which one is selected; recolouring the
                    // label as well made the list look like it had one item
                    // styled differently rather than one item chosen.
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The radio mark.
///
/// Drawn rather than using Material's [Radio]: that one wants a `groupValue`
/// and an `onChanged`, both deprecated in Flutter 3.32 in favour of a
/// `RadioGroup` ancestor, and it brings its own padding and splash that fight
/// the row's.
class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final grey = isDark ? Colors.grey[400]! : Colors.grey[600]!;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeInOut,
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? _accent : grey,
          width: selected ? 2 : 1.5,
        ),
      ),
      child: AnimatedScale(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        scale: selected ? 1 : 0,
        child: Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: _accent,
          ),
        ),
      ),
    );
  }
}

/// A ticked filter in the Active Filters row: a removable capsule with a
/// trailing ×.
class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark ? _darkActiveFill : _tintSolid;
    final outline = isDark ? _darkActiveBorder : _accent.withValues(alpha: 0.3);
    final text = isDark ? _darkActiveText : _accent;

    return GestureDetector(
      onTap: onRemove,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(_radiusLg),
          border: Border.all(color: outline, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: text,
              ),
            ),
            const SizedBox(width: 6),
            HugeIcon(
              icon: HugeIcons.strokeRoundedMultiplicationSign,
              color: text,
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}

/// One of Odoo's filters, as a toggle: a rounded square (radius 8), no
/// checkmark. Picked, it is solid brand colour with white w600 text; at rest
/// a pale brand box with a grey outline (neutral grey in dark mode).
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color fill;
    final Color outline;
    final Color text;
    if (selected) {
      fill = _accent;
      outline = _accent;
      text = Colors.white;
    } else if (isDark) {
      fill = _darkOptionFill;
      outline = _darkOptionBorder;
      text = Colors.white;
    } else {
      fill = _tintSolid;
      outline = Colors.grey[300]!;
      text = Colors.black87;
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        // 1px less than the 8×12 inset, to make room for the outline.
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 11),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(color: outline),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: text,
            fontSize: 13,
            fontWeight: selected || isDark ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// A heading inside a filter tab: 14px w600 grey, [top] above and 12 below.
/// Pass [color] for the brand-coloured "Active Filters" heading.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.color, this.top = 24});

  final String text;
  final Color? color;
  final double top;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 12),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: color ?? (isDark ? Colors.grey[400] : Colors.grey[600]),
        ),
      ),
    );
  }
}

/// A date-range end, shown as the picked date once there is one.
///
/// Border, label and icons all take the brand colour, like the app's other
/// outlined buttons. Once a date is picked a cross appears at the end of the
/// button to clear it again.
class _DateButton extends StatelessWidget {
  const _DateButton({
    super.key,
    required this.label,
    required this.controller,
    required this.onPicked,
    required this.onCleared,
    this.clearKey,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onPicked;

  /// Called when the cross is tapped, to take this end of the range back to
  /// empty.
  final VoidCallback onCleared;

  /// Identifies the cross for tests.
  final Key? clearKey;

  Future<void> _pick(BuildContext context, String value) async {
    final picked = await showMoboDatePicker(
      context,
      initialDate: _parse(value) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Select $label',
    );
    // Null means the picker was dismissed, which must leave the range be.
    if (picked != null) {
      onPicked('${picked.day}-${picked.month}-${picked.year}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final value = controller.text.trim();
    final isSet = value.isNotEmpty;

    // Empty, it reads like an unselected option chip; picked, like an Active
    // Filters chip.
    const primary = _accent;
    final iconColor = isDark ? Colors.white70 : Colors.grey[600]!;
    final activeColor = isDark ? _darkActiveText : primary;
    final fill = !isDark
        ? _tintSolid
        : (isSet ? _darkActiveFill : _darkOptionFill);
    final outline = isSet
        ? (isDark ? _darkActiveBorder : primary.withValues(alpha: 0.3))
        : (isDark ? _darkOptionBorder : Colors.grey[300]!);
    final radius = BorderRadius.circular(_radiusSm);

    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: outline),
      ),
      child: InkWell(
        onTap: () => _pick(context, value),
        borderRadius: radius,
        // A fixed height, so the field is the same size empty or filled.
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.only(left: 14, right: 6),
            child: Row(
              children: [
                HugeIcon(
                  icon: HugeIcons.strokeRoundedCalendar03,
                  size: 16,
                  color: isSet ? activeColor : iconColor,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isSet ? value : label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isSet ? FontWeight.w500 : FontWeight.w400,
                      color: isSet ? activeColor : iconColor,
                    ),
                  ),
                ),
                if (isSet)
                  InkResponse(
                    key: clearKey,
                    onTap: onCleared,
                    radius: 18,
                    child: SizedBox.square(
                      dimension: 32,
                      child: Icon(
                        Icons.clear,
                        size: 16,
                        color: isDark ? activeColor : iconColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static DateTime? _parse(String value) {
    if (value.isEmpty) return null;
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null) return null;
    return DateTime(year, month, day);
  }
}
