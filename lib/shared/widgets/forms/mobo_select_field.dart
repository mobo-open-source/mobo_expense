import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/theme/app_theme.dart';
import 'mobo_field_shell.dart';

/// Popup surface in dark mode and the search box fill inside it, matching the
/// reference app's dropdown panels (AppColors.dialogDark / searchDark).
const Color _panelDark = Color(0xFF1E1E1E);
const Color _searchDark = Color(0xFF2A2A2A);

/// One selectable option in a [MoboMultiSelectField].
class MoboSelectOption<T> {
  final T value;
  final String label;

  /// Optional leading visual — an avatar for a person, say.
  final Widget? leading;

  const MoboSelectOption({
    required this.value,
    required this.label,
    this.leading,
  });
}

/// A multi-select field (§7).
///
/// The closed field shows the selected values as pill chips — pale primary
/// tint, radius 20, a 35%-alpha primary border, each with a close icon — plus
/// a trailing chevron. Past [maxVisibleChips] the remainder collapses into a
/// `+N more` chip so the field can't grow without bound.
///
/// Tapping opens a panel anchored directly beneath the field: a title, an
/// optional search box, a right-aligned "Done" above a divider, then the
/// options with a **square** checkbox on the trailing edge (§7 specifies a
/// square checkbox rather than Material's round one).
class MoboMultiSelectField<T> extends StatefulWidget {
  final String? label;
  final bool isRequired;
  final String hintText;
  final List<MoboSelectOption<T>> options;
  final List<T> selected;
  final ValueChanged<List<T>> onChanged;
  final String? errorText;

  /// Title of the picker panel. Defaults to the field's own label.
  final String? panelTitle;

  /// Hard cap on visible chips, on top of what actually fits on one line.
  ///
  /// The row collapses whichever limit bites first, so a handful of short
  /// tags still collapses at this count rather than filling the field.
  final int maxVisibleChips;

  /// Adds a search box to the panel, for long option lists.
  ///
  /// Off by default, matching [MoboSingleSelectField]: a short, fixed list —
  /// a handful of taxes, say — reads better as just the options, and a
  /// search box over three items is clutter, not a convenience. The default
  /// used to be `true`, which meant a caller that simply didn't set this —
  /// as two of this field's four call sites in the app didn't — got a search
  /// box unconditionally, even over a two-item list, while the others
  /// correctly gated it on the option count.
  final bool searchable;

  const MoboMultiSelectField({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.label,
    this.isRequired = false,
    this.hintText = 'Select',
    this.errorText,
    this.panelTitle,
    this.maxVisibleChips = 2,
    this.searchable = false,
  });

  @override
  State<MoboMultiSelectField<T>> createState() =>
      _MoboMultiSelectFieldState<T>();
}

class _MoboMultiSelectFieldState<T> extends State<MoboMultiSelectField<T>> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _overlay;

  bool get _isOpen => _overlay != null;

  @override
  void dispose() {
    // Removed directly rather than through _close(), which calls setState.
    _overlay?.remove();
    _overlay = null;
    super.dispose();
  }

  void _toggle() {
    if (_isOpen) {
      _close();
      return;
    }

    // A keyboard left open would push the anchored panel off screen.
    FocusScope.of(context).unfocus();

    final box = context.findRenderObject() as RenderBox?;
    final media = MediaQuery.of(context);
    final fieldWidth = box?.size.width ?? media.size.width;
    final fieldHeight = box?.size.height ?? 0;

    // Where the field sits decides which way the panel opens. A field low on
    // a scrolling form has nothing below it, and a panel that always dropped
    // downward would hang off the bottom of the screen.
    final fieldTop = box?.localToGlobal(Offset.zero).dy ?? 0;
    final fieldBottom = fieldTop + fieldHeight;
    final spaceBelow = media.size.height - media.padding.bottom - fieldBottom;
    final spaceAbove = fieldTop - media.padding.top;

    const gap = 6.0;
    const minPanelHeight = 180.0;

    final openUpwards =
        spaceBelow < minPanelHeight + gap && spaceAbove > spaceBelow;

    // Never taller than the room actually available on the chosen side, so
    // the panel scrolls internally instead of overflowing. The floor is the
    // height of the panel's own chrome (title, search box, Clear All/Done):
    // cap it below that and those fixed rows overflow the panel instead of
    // the option list shrinking.
    final available = (openUpwards ? spaceAbove : spaceBelow) - gap - 8;
    final maxPanelHeight = available.clamp(180.0, 380.0);

    _overlay = OverlayEntry(
      builder: (_) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _close,
            ),
          ),
          Positioned(
            width: fieldWidth,
            child: CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              // Anchoring the panel's bottom edge to the field's top edge is
              // what makes it grow upward rather than down.
              targetAnchor: openUpwards
                  ? Alignment.topLeft
                  : Alignment.bottomLeft,
              followerAnchor: openUpwards
                  ? Alignment.bottomLeft
                  : Alignment.topLeft,
              offset: Offset(0, openUpwards ? -gap : gap),
              child: _MoboMultiSelectPanel<T>(
                title: widget.panelTitle ?? widget.label ?? 'Select',
                options: widget.options,
                initiallySelected: widget.selected,
                searchable: widget.searchable,
                maxHeight: maxPanelHeight,
                onDone: (values) {
                  widget.onChanged(values);
                  _close();
                },
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_overlay!);
    setState(() {});
  }

  void _close() {
    _overlay?.remove();
    _overlay = null;
    if (mounted) setState(() {});
    // Leave nothing focused once the panel goes away, so a restored focus
    // can't reopen a sibling typeahead on its own. Deferred a frame so it
    // runs after any focus restoration of its own.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusManager.instance.primaryFocus?.unfocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chosen = widget.options
        .where((o) => widget.selected.contains(o.value))
        .toList();

    return CompositedTransformTarget(
      link: _link,
      child: MoboFieldShell(
        label: widget.label,
        isRequired: widget.isRequired,
        errorText: widget.errorText,
        isFocused: _isOpen,
        onTap: _toggle,
        child: Row(
          children: [
            Expanded(
              child: chosen.isEmpty
                  ? Text(
                      widget.hintText,
                      style: TextStyle(
                        color: Colors.grey[500],
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w400,
                        fontSize: 14,
                      ),
                    )
                  : _ChipRow(
                      options: chosen,
                      maxVisibleChips: widget.maxVisibleChips,
                      onRemove: (value) => widget.onChanged(
                        widget.selected.where((v) => v != value).toList(),
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            // Thin-stroke chevron, same as the mobo Sales dropdown selectors.
            HugeIcon(
              icon: _isOpen
                  ? HugeIcons.strokeRoundedArrowUp01
                  : HugeIcons.strokeRoundedArrowDown01,
              size: 24,
              color: isDark ? Colors.white70 : const Color(0xff7F7F7F),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays the selected chips out on a **single line**, collapsing whatever
/// does not fit into a `+N more` capsule.
///
/// A plain [Wrap] let the chips run onto a second and third row, growing the
/// field down the form — four tags was enough to do it. Measuring means the
/// collapse point follows the actual labels, so a few long tag names
/// collapse as readily as many short ones.
class _ChipRow extends StatelessWidget {
  final List<MoboSelectOption<dynamic>> options;
  final int maxVisibleChips;
  final void Function(dynamic value) onRemove;

  const _ChipRow({
    required this.options,
    required this.maxVisibleChips,
    required this.onRemove,
  });

  /// Rendered width of a selected chip carrying [label].
  ///
  /// Mirrors _SelectedChip's own padding (10 each side), the 4px gap and the
  /// 14px close icon.
  static double _chipWidth(String label, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
      ),
      maxLines: 1,
      textScaler: scaler,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width + 10 + 4 + 14 + 10;
  }

  /// Rendered width of the `+N more` capsule (10px padding each side).
  static double _overflowWidth(int count, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(
        text: '+$count more',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
      maxLines: 1,
      textScaler: scaler,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width + 20;
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    const spacing = 6.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;

        var fitCount = 0;
        var used = 0.0;

        for (var i = 0; i < options.length && i < maxVisibleChips; i++) {
          final width = _chipWidth(options[i].label, scaler);
          final needed = used + (i == 0 ? 0 : spacing) + width;

          // Room must be left for the capsule whenever anything would be
          // hidden, or it would be the thing that overflows.
          final hiddenAfterThis = options.length - (i + 1);
          final reserve = hiddenAfterThis > 0
              ? spacing + _overflowWidth(hiddenAfterThis, scaler)
              : 0.0;

          if (needed + reserve > available) break;
          used = needed;
          fitCount = i + 1;
        }

        // Always show at least one chip: an empty field reading only
        // "+5 more" says less than a name plus a count.
        if (fitCount == 0) fitCount = 1;

        final visible = options.take(fitCount).toList();
        final hidden = options.length - visible.length;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0) const SizedBox(width: spacing),
              Flexible(
                child: _SelectedChip(
                  label: visible[i].label,
                  leading: visible[i].leading,
                  onRemove: () => onRemove(visible[i].value),
                ),
              ),
            ],
            if (hidden > 0) ...[
              const SizedBox(width: spacing),
              _OverflowChip(count: hidden),
            ],
          ],
        );
      },
    );
  }
}

/// A selected value (§7): pale primary tint, radius 20, 35%-alpha primary
/// border, 13px w500 primary text and a close affordance.
class _SelectedChip extends StatelessWidget {
  final String label;
  final Widget? leading;
  final VoidCallback onRemove;

  const _SelectedChip({
    required this.label,
    required this.onRemove,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: primary.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: primary,
              ),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(20),
            child: Icon(Icons.close, size: 14, color: primary),
          ),
        ],
      ),
    );
  }
}

/// The `+N more` chip: brand-coloured text with no fill, so it reads as a
/// count rather than another selected value.
class _OverflowChip extends StatelessWidget {
  final int count;

  const _OverflowChip({required this.count});

  @override
  Widget build(BuildContext context) {
    // Same padding as before, so the width the chip row reserves for it
    // (10px each side) still matches.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        '+$count more',
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: AppTheme.primaryColor,
        ),
      ),
    );
  }
}

/// The panel anchored under the field.
class _MoboMultiSelectPanel<T> extends StatefulWidget {
  final String title;
  final List<MoboSelectOption<T>> options;
  final List<T> initiallySelected;
  final bool searchable;
  final ValueChanged<List<T>> onDone;

  /// How tall the panel may grow, decided by the space available on
  /// whichever side of the field it opened.
  final double maxHeight;

  const _MoboMultiSelectPanel({
    required this.title,
    required this.options,
    required this.initiallySelected,
    required this.searchable,
    required this.maxHeight,
    required this.onDone,
  });

  @override
  State<_MoboMultiSelectPanel<T>> createState() =>
      _MoboMultiSelectPanelState<T>();
}

class _MoboMultiSelectPanelState<T> extends State<_MoboMultiSelectPanel<T>> {
  late final Set<T> _selected = {...widget.initiallySelected};
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  /// Options with the already-selected ones first, fixed when the panel
  /// opens (as the reference does) so rows don't jump as boxes are ticked.
  late final List<MoboSelectOption<T>> _sorted = [
    ...widget.options.where((o) => _selected.contains(o.value)),
    ...widget.options.where((o) => !_selected.contains(o.value)),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MoboSelectOption<T>> get _visibleOptions {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _sorted;
    return _sorted.where((o) => o.label.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final options = _visibleOptions;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, -8 * (1 - value)),
          child: Transform.scale(
            scale: 0.96 + 0.04 * value,
            alignment: Alignment.topCenter,
            child: child,
          ),
        ),
      ),
      child: Material(
        elevation: 4,
        color: isDark ? _panelDark : Colors.white,
        surfaceTintColor: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header: title, search, Clear All / Done, over a hairline.
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isDark ? Colors.grey[700]! : moboDivider,
                      width: 0.8,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Text(
                        widget.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                    // The reference always shows the search box here, so
                    // [searchable] no longer gates it.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        style: TextStyle(
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1E1E1E),
                          fontWeight: FontWeight.w400,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search...',
                          hintStyle: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 14,
                          ),
                          filled: true,
                          fillColor: isDark
                              ? _searchDark
                              : const Color(0xFFF3F4F6),
                          prefixIcon: Icon(
                            Icons.search,
                            size: 20,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _selected.isEmpty
                                ? null
                                : () => setState(_selected.clear),
                            child: Text(
                              'Clear All',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: _selected.isEmpty
                                    ? Colors.grey[400]
                                    : (isDark
                                          ? Colors.white70
                                          : Colors.black54),
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => widget.onDone(_selected.toList()),
                            child: Text(
                              'Done',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Flexible(
                child: options.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _NoMatches(),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: options.length,
                        itemBuilder: (context, index) {
                          final option = options[index];
                          final checked = _selected.contains(option.value);
                          final delay = index * 30;

                          return TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: Duration(milliseconds: 160 + delay),
                            curve: Curves.easeOut,
                            builder: (context, value, child) => Opacity(
                              opacity: value,
                              child: Transform.translate(
                                offset: Offset(0, 10 * (1 - value)),
                                child: child,
                              ),
                            ),
                            child: InkWell(
                              onTap: () => setState(() {
                                if (checked) {
                                  _selected.remove(option.value);
                                } else {
                                  _selected.add(option.value);
                                }
                              }),
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  left: 16,
                                  right: 4,
                                  top: 4,
                                  bottom: 4,
                                ),
                                child: Row(
                                  children: [
                                    if (option.leading != null) ...[
                                      option.leading!,
                                      const SizedBox(width: 10),
                                    ],
                                    Expanded(
                                      child: Text(
                                        option.label,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.normal,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    IgnorePointer(
                                      child: Checkbox(
                                        value: checked,
                                        onChanged: (_) {},
                                        checkColor: Colors.white,
                                        fillColor:
                                            WidgetStateProperty.resolveWith<
                                              Color
                                            >(
                                              (states) =>
                                                  states.contains(
                                                    WidgetState.selected,
                                                  )
                                                  ? primary
                                                  : Colors.transparent,
                                            ),
                                        side: BorderSide(
                                          color: primary,
                                          width: 1.5,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A single-select field sharing the multi-select's shell and panel.
///
/// Odoo many2one fields — an activity's type or assignee — take exactly one
/// value, so this closes on pick rather than waiting for a Done tap, and
/// shows the chosen value as text rather than a removable chip.
///
/// When [searchable] is on, the closed field is the search box: typing into
/// it filters the panel directly, the way Odoo's own many2one widget works.
/// There used to be a second, separate search field inside the opened panel,
/// duplicating the one the user had just tapped to get there — one search
/// box, where the user already is, reads far cleaner.
class MoboSingleSelectField<T> extends StatefulWidget {
  final String? label;
  final bool isRequired;
  final String hintText;
  final List<MoboSelectOption<T>> options;
  final T? selected;
  final ValueChanged<T?> onChanged;
  final String? errorText;
  final String? panelTitle;
  final bool searchable;

  /// Shown at the leading edge of the closed field.
  final Widget? prefixIcon;

  /// Whether a chosen value can be cleared from the closed field. Turn off
  /// for a field the record cannot be saved without.
  final bool allowClear;

  /// Called as the user types into the field, for lists that are searched on
  /// the server (an Odoo `name_search`, say) rather than held in full on the
  /// client. When supplied, [options] is shown as-is instead of being
  /// filtered locally — the caller's own results are the filter.
  final ValueChanged<String>? onSearchChanged;

  /// False locks the field to whatever [selected] already is: no tap, no
  /// search, no clear — just the chosen value, dimmed to read as read-only.
  /// For a field a specific user is not allowed to change (an expense's
  /// employee, for a non-admin) rather than one that merely has nothing to
  /// pick from yet.
  final bool enabled;

  /// Shows a spinner and a "Loading..." hint in place of the field's value
  /// while options are still being fetched, and blocks interaction.
  final bool isLoading;

  const MoboSingleSelectField({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.label,
    this.isRequired = false,
    this.hintText = 'Select',
    this.errorText,
    this.panelTitle,
    this.searchable = false,
    this.prefixIcon,
    this.allowClear = true,
    this.onSearchChanged,
    this.enabled = true,
    this.isLoading = false,
  });

  @override
  State<MoboSingleSelectField<T>> createState() =>
      _MoboSingleSelectFieldState<T>();
}

class _MoboSingleSelectFieldState<T> extends State<MoboSingleSelectField<T>> {
  final LayerLink _link = LayerLink();
  final FocusNode _searchFocusNode = FocusNode();
  late final TextEditingController _searchController;
  OverlayEntry? _overlay;

  /// Set for the one frame between committing a pick and the focus listener
  /// firing, so that listener does not stomp the label just written in with
  /// whatever `widget.selected` still reads before the parent's rebuild
  /// catches up.
  bool _justPicked = false;

  bool get _isOpen => _overlay != null;

  MoboSelectOption<T>? get _chosen {
    for (final option in widget.options) {
      if (option.value == widget.selected) return option;
    }
    return null;
  }

  /// The options the panel actually shows. Server-searched lists are shown
  /// as-is — the caller's results are already the filter; a purely local
  /// list is narrowed here from what has been typed.
  List<MoboSelectOption<T>> get _visibleOptions {
    if (!widget.searchable || widget.onSearchChanged != null) {
      return widget.options;
    }
    final query = _searchController.text.trim().toLowerCase();
    // The field shows the current pick's own label, so tapping it re-runs the
    // search with that text. Treat it as an empty query and list everything
    // (current pick first) instead of narrowing to the one item chosen.
    final chosenLabel = _chosen?.label.trim().toLowerCase();
    final all = query.isEmpty || query == chosenLabel;
    final results = all
        ? widget.options
        : widget.options
              .where((option) => option.label.toLowerCase().contains(query))
              .toList();
    return _selectedFirst(results);
  }

  /// Moves the current selection to the front of [list].
  List<MoboSelectOption<T>> _selectedFirst(List<MoboSelectOption<T>> list) {
    final index = list.indexWhere((o) => o.value == widget.selected);
    if (widget.selected == null || index <= 0) return list;
    return [list[index], ...list.sublist(0, index), ...list.sublist(index + 1)];
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: _chosen?.label ?? '');
    _searchFocusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(MoboSingleSelectField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Server-searched results arrive after the panel was built, so the open
    // overlay has to be told to pick them up.
    //
    // Deferred to after this frame: didUpdateWidget runs during build, and
    // marking an OverlayEntry dirty then throws, because the entry is a
    // sibling of the widget being built rather than a descendant of it.
    if (_isOpen && !identical(oldWidget.options, widget.options)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _overlay?.markNeedsBuild();
      });
    }

    // A selection made outside this field — a parent clearing it, or
    // restoring a saved value — has to be reflected in the search box too,
    // as long as the user is not actively typing in it right now.
    if (widget.searchable &&
        oldWidget.selected != widget.selected &&
        !_searchFocusNode.hasFocus) {
      _searchController.text = _chosen?.label ?? '';
    }
  }

  @override
  void dispose() {
    _overlay?.remove();
    _overlay = null;
    _searchFocusNode.removeListener(_handleFocusChange);
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_searchFocusNode.hasFocus) {
      if (!_isOpen) _open();
      // Highlighted so the first keystroke replaces the current value,
      // rather than the user having to clear it by hand before searching.
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _searchController.text.length,
      );
      return;
    }

    // Focus was lost — by picking a value, or by tapping away. A pick has
    // already written its own label into the field; anything else reverts
    // to whatever is actually selected, so a search left mid-type never
    // lingers as if it were the value.
    _close();
    if (!_justPicked) {
      _searchController.text = _chosen?.label ?? '';
    }
    _justPicked = false;
  }

  void _toggle() {
    if (_isOpen) {
      _close();
    } else {
      _open();
    }
  }

  void _open() {
    if (_isOpen) return;

    final box = context.findRenderObject() as RenderBox?;
    final media = MediaQuery.of(context);
    final fieldWidth = box?.size.width ?? media.size.width;
    final fieldHeight = box?.size.height ?? 0;

    final fieldTop = box?.localToGlobal(Offset.zero).dy ?? 0;
    final spaceBelow =
        media.size.height - media.padding.bottom - (fieldTop + fieldHeight);
    final spaceAbove = fieldTop - media.padding.top;

    const gap = 6.0;
    const minPanelHeight = 180.0;
    final openUpwards =
        spaceBelow < minPanelHeight + gap && spaceAbove > spaceBelow;
    final available = (openUpwards ? spaceAbove : spaceBelow) - gap - 8;

    _overlay = OverlayEntry(
      builder: (_) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              // Unfocusing runs the "revert if nothing was picked" logic for a
              // searchable field. A regular single-select never holds focus,
              // so unfocusing alone leaves its panel open on an outside tap;
              // closing directly covers both.
              onTap: () {
                _searchFocusNode.unfocus();
                _close();
              },
            ),
          ),
          Positioned(
            width: fieldWidth,
            child: CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: openUpwards
                  ? Alignment.topLeft
                  : Alignment.bottomLeft,
              followerAnchor: openUpwards
                  ? Alignment.bottomLeft
                  : Alignment.topLeft,
              offset: Offset(0, openUpwards ? -gap : gap),
              child: _MoboSingleSelectPanel<T>(
                options: _visibleOptions,
                selected: widget.selected,
                maxHeight: available.clamp(180.0, 260.0),
                onPicked: (option) {
                  _justPicked = true;
                  widget.onChanged(option.value);
                  _searchController.text = option.label;
                  // A searchable field closes through its focus listener.
                  // A regular single-select never gives this node focus, so
                  // unfocus() alone is a no-op and leaves its overlay open.
                  // Close directly in both cases; the focus listener's close
                  // call is harmless once the overlay has been removed.
                  _close();
                  _searchFocusNode.unfocus();
                },
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_overlay!);
    setState(() {});
  }

  void _close() {
    if (_overlay == null) return;
    _overlay?.remove();
    _overlay = null;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chosen = _chosen;
    final interactive = widget.enabled && !widget.isLoading;
    final showSearchField = widget.searchable && interactive;

    return Opacity(
      opacity: widget.enabled ? 1 : 0.6,
      child: CompositedTransformTarget(
        link: _link,
        child: MoboFieldShell(
          label: widget.label,
          isRequired: widget.isRequired,
          errorText: widget.errorText,
          isFocused: _isOpen,
          // The searchable field opens through the text field gaining focus,
          // not a tap on the shell — the two would otherwise race for the same
          // tap and toggle the panel open then immediately shut. Disabled,
          // neither path should open it at all.
          onTap: !interactive
              ? null
              : widget.searchable
              ? null
              : _toggle,
          child: Row(
            children: [
              if (widget.isLoading) ...[
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).primaryColor,
                  ),
                ),
                const SizedBox(width: 10),
              ] else if (widget.prefixIcon != null) ...[
                widget.prefixIcon!,
                const SizedBox(width: 10),
              ],
              if (chosen?.leading != null) ...[
                chosen!.leading!,
                const SizedBox(width: 8),
              ],
              Expanded(
                child: showSearchField
                    ? TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        style: GoogleFonts.manrope(
                          fontSize: 14,
                          fontWeight: chosen != null
                              ? FontWeight.w500
                              : FontWeight.w400,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          // As in MoboTextField: a null focusedBorder falls
                          // back to the theme's outline, which would be a
                          // second border inside the shell's own.
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: widget.hintText,
                          hintStyle: GoogleFonts.manrope(
                            fontSize: 14,
                            fontStyle: FontStyle.italic,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                        onChanged: (value) {
                          widget.onSearchChanged?.call(value);
                          // Repaints this field's own local filter, and — since
                          // the panel lives in the Overlay rather than under
                          // this widget — separately tells it to rebuild too.
                          setState(() {});
                          _overlay?.markNeedsBuild();
                        },
                      )
                    : Text(
                        widget.isLoading
                            ? 'Loading...'
                            : (chosen?.label ?? widget.hintText),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          fontSize: 14,
                          fontWeight: chosen == null
                              ? FontWeight.w400
                              : FontWeight.w500,
                          fontStyle: chosen == null
                              ? FontStyle.italic
                              : FontStyle.normal,
                          color: chosen == null
                              ? (isDark ? Colors.white38 : Colors.black38)
                              : (isDark ? Colors.white : Colors.black),
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              // A clear affordance once something is chosen, a chevron while
              // the field is still empty: with a value present, clearing is the
              // action worth one tap — reopening the list is what tapping the
              // field already does. Neither appears when the field is locked —
              // there is nothing for either to do.
              if (!interactive)
                const SizedBox.shrink()
              else if (chosen != null && widget.allowClear)
                // A 36x30 target around a 18pt glyph. The icon on its own was
                // the whole target, which is half the size a fingertip needs
                // and sits inside the field's own tap area — a near miss
                // reopened the list instead of clearing.
                Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      // Clears and reopens the full list rather than leaving
                      // the field empty and closed.
                      widget.onChanged(null);
                      _searchController.clear();
                      if (widget.searchable) {
                        if (_searchFocusNode.hasFocus) {
                          if (!_isOpen) _open();
                        } else {
                          _searchFocusNode.requestFocus();
                        }
                      } else if (!_isOpen) {
                        _open();
                      }
                    },
                    // 30 tall, so with the field's 10px vertical padding it
                    // still fits the 50px minimum height: a taller target
                    // grew the field the moment a value was chosen.
                    child: SizedBox(
                      width: 36,
                      height: 30,
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: isDark ? Colors.white38 : Colors.black45,
                      ),
                    ),
                  ),
                )
              else
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.searchable
                      ? () => _searchFocusNode.hasFocus
                            ? _searchFocusNode.unfocus()
                            : _searchFocusNode.requestFocus()
                      : null,
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowDown01,
                    size: 24,
                    color: isDark ? Colors.white70 : const Color(0xff7F7F7F),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoboSingleSelectPanel<T> extends StatefulWidget {
  final List<MoboSelectOption<T>> options;
  final T? selected;
  final double maxHeight;
  final ValueChanged<MoboSelectOption<T>> onPicked;

  const _MoboSingleSelectPanel({
    required this.options,
    required this.selected,
    required this.maxHeight,
    required this.onPicked,
  });

  @override
  State<_MoboSingleSelectPanel<T>> createState() =>
      _MoboSingleSelectPanelState<T>();
}

class _MoboSingleSelectPanelState<T> extends State<_MoboSingleSelectPanel<T>> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final options = widget.options;

    return Material(
      type: MaterialType.card,
      elevation: 6,
      color: isDark ? _panelDark : Colors.white,
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: options.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  heightFactor: 1,
                  child: _NoMatches(),
                ),
              )
            : ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final option = options[index];
                  final isSelected = option.value == widget.selected;

                  return InkWell(
                    // Single-select commits immediately; there is no Done
                    // step to confirm one choice.
                    onTap: () => widget.onPicked(option),
                    child: Container(
                      color: isSelected
                          ? primary.withValues(alpha: isDark ? 0.15 : 0.08)
                          : Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          if (option.leading != null) ...[
                            option.leading!,
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Text(
                              option.label,
                              style: GoogleFonts.manrope(
                                fontSize: 14,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: isSelected
                                    ? primary
                                    : (isDark ? Colors.white : Colors.black87),
                              ),
                            ),
                          ),
                          if (isSelected)
                            Icon(Icons.check_rounded, color: primary, size: 18),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _NoMatches extends StatelessWidget {
  const _NoMatches();

  @override
  Widget build(BuildContext context) {
    return Text(
      'No matches',
      style: GoogleFonts.manrope(fontSize: 13, color: Colors.grey[500]),
    );
  }
}
