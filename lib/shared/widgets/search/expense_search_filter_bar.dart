import 'package:flutter/material.dart';

/// Search field plus filter button for a list screen's header.
///
/// A 48pt white (or grey-850) rounded field carrying an offset shadow, with a
/// separate 48×48 filter button beside it rather than a filter icon tucked
/// inside the field — the field is for typing, the button is for tapping, and
/// putting the second inside the first made the search box look unusable.
///
/// The row underneath carries the active-filter summary on the left and
/// whatever pagination controls the caller supplies on the right.
class ExpenseSearchFilterBar extends StatelessWidget {
  /// Completes the "Search by …" hint shown while the field is unfocused.
  final String title;

  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Called after the clear button has emptied the field, so the caller can
  /// reload the unsearched list. Not [onChanged]: the caller usually waits for
  /// typing to settle there, and clearing is a finished action, not typing.
  final VoidCallback? onCleared;

  /// Opens the filter sheet. The button is rendered regardless so the bar
  /// keeps its shape; pass null only to disable it.
  final VoidCallback? onFilterPressed;

  /// Identifies the filter button for tests that drive the sheet.
  final Key? filterButtonKey;

  /// Left of the summary row — the caller's own active-filters badge, so each
  /// screen keeps the badge it already uses instead of this widget imposing a
  /// second, competing chip style.
  final Widget? leading;

  /// Spinner at the field's trailing edge while a search runs.
  final bool isSearchLoading;

  /// Right of the summary row — the caller's own pagination controls, so this
  /// widget stays independent of how a page counts itself.
  final Widget? trailing;

  const ExpenseSearchFilterBar({
    super.key,
    required this.title,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.onCleared,
    this.onFilterPressed,
    this.filterButtonKey,
    this.leading,
    this.isSearchLoading = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: _SearchField(
                  controller: controller,
                  title: title,
                  isDark: isDark,
                  isSearchLoading: isSearchLoading,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  onCleared: onCleared,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[850]! : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _searchShadow,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: filterButtonKey,
                    borderRadius: BorderRadius.circular(12),
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    onTap: onFilterPressed,
                    // Material's outlined filter funnel, centred in the button.
                    child: Center(
                      child: Icon(
                        Icons.filter_alt_outlined,
                        size: 22,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF5F5F5F),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Skipped entirely when the caller supplies neither, so screens that
        // keep their badge and pagination in the body don't get a blank strip.
        if (leading != null || trailing != null)
          Padding(
            // 10 above the pills; 4 below plus the list's own 6 top padding
            // makes 10 below, so the gap is the same on both sides.
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                // Never overflows on a narrow phone, and still lets the two
                // sides sit at opposite ends on a wide one.
                constraints: BoxConstraints(
                  minWidth: MediaQuery.sizeOf(context).width - 32,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    leading ?? const SizedBox.shrink(),
                    trailing ?? const SizedBox.shrink(),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Pill and rounded search bars only.
const List<BoxShadow> _searchShadow = [
  BoxShadow(
    color: Color(0x0A000000),
    offset: Offset(3, 11),
    blurRadius: 8.5,
    spreadRadius: -3,
  ),
];

/// The search field itself.
///
/// Owns a [FocusNode] so the hint ("Search by …") is hidden as soon as the
/// field is focused, and restored when focus is lost while empty.
class _SearchField extends StatefulWidget {
  final TextEditingController? controller;
  final String title;
  final bool isDark;
  final bool isSearchLoading;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onCleared;

  const _SearchField({
    required this.controller,
    required this.title,
    required this.isDark,
    required this.isSearchLoading,
    required this.onChanged,
    required this.onSubmitted,
    required this.onCleared,
  });

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    widget.controller?.addListener(_onTextChanged);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  bool get _hasText => widget.controller?.text.isNotEmpty ?? false;

  /// The clear button follows the text, however it changed — typed, cleared
  /// here, or emptied by the screen when a filter is applied.
  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _SearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onTextChanged);
      widget.controller?.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850]! : Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: _searchShadow,
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        style: TextStyle(
          color: isDark ? Colors.white : const Color(0xff1E1E1E),
          fontWeight: FontWeight.w400,
          fontSize: 15,
          letterSpacing: 0,
        ),
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          isCollapsed: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 14,
          ),
          hintText: _focusNode.hasFocus ? '' : 'Search by ${widget.title}',
          hintStyle: TextStyle(
            color: isDark ? Colors.grey[400]! : Colors.grey[600]!,
            fontWeight: FontWeight.w400,
            fontSize: 15,
            letterSpacing: 0,
          ),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 14, right: 8),
            child: Icon(
              Icons.search,
              size: 22,
              color: isDark ? Colors.grey[400]! : Colors.grey[600]!,
            ),
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 0,
            minHeight: 0,
          ),
          suffixIcon: widget.isSearchLoading
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Theme.of(context).primaryColor,
                    ),
                  ),
                )
              : _hasText
              ? IconButton(
                  key: const Key('search_clear'),
                  tooltip: 'Clear search',
                  splashRadius: 18,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: isDark ? Colors.grey[400]! : Colors.grey[600]!,
                  ),
                  onPressed: () {
                    widget.controller?.clear();
                    widget.onCleared?.call();
                  },
                )
              : null,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }
}
