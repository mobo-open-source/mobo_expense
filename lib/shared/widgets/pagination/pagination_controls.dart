import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// Pagination controls for a paged list/table view .
///
/// A bordered counter pill (`height: 36`, fully rounded, 13px w600 text)
/// followed by 20px circular-ripple arrow buttons in the brand colour.
/// Disabled arrows dim rather than disappearing, so the control doesn't
/// change width as the user pages.
///
/// The pill deliberately carries **no** `BoxShadow`: shadows are reserved for
/// cards and panels, and the pill reads as a chip, not a surface.
///
/// What is shown depends on the list size:
///  * no records — nothing at all, not even a "0 of 0" pill;
///  * up to [pageSize] records — only the count pill, as the list fits on one
///    page and the arrows could never do anything;
///  * more than [pageSize] records — the count pill and the arrows.
class PaginationControls extends StatelessWidget {
  final bool canGoToPreviousPage;
  final bool canGoToNextPage;
  final VoidCallback onPreviousPage;
  final VoidCallback onNextPage;
  final String paginationText;

  /// Total records the list holds, across all pages.
  final int totalRecords;

  /// Records per page; the arrows appear only when [totalRecords] exceeds it.
  final int pageSize;
  final bool isDark;
  final ThemeData theme;

  const PaginationControls({
    super.key,
    required this.canGoToPreviousPage,
    required this.canGoToNextPage,
    required this.onPreviousPage,
    required this.onNextPage,
    required this.paginationText,
    required this.totalRecords,
    required this.pageSize,
    required this.isDark,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    if (totalRecords <= 0) return const SizedBox.shrink();
    final showArrows = totalRecords > pageSize;

    // Same as mobo Events: black arrows (white in dark mode); one with
    // nowhere to go dims to grey[400] / grey[600] and stays in its slot.
    final Color activeColor = isDark ? Colors.white : Colors.black;
    final Color disabledColor = isDark ? Colors.grey[600]! : Colors.grey[400]!;

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isDark ? Colors.grey[800] : Colors.grey[100],
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
            ),
          ),
          child: Text(
            paginationText,
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black87,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (showArrows) ...[
          const SizedBox(width: 4),
          _ArrowButton(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            enabled: canGoToPreviousPage,
            onTap: onPreviousPage,
            activeColor: activeColor,
            disabledColor: disabledColor,
          ),
          _ArrowButton(
            icon: HugeIcons.strokeRoundedArrowRight01,
            enabled: canGoToNextPage,
            onTap: onNextPage,
            activeColor: activeColor,
            disabledColor: disabledColor,
          ),
        ],
      ],
    );
  }
}

class _ArrowButton extends StatelessWidget {
  final List<List<dynamic>> icon;
  final bool enabled;
  final VoidCallback onTap;
  final Color activeColor;
  final Color disabledColor;

  const _ArrowButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
    required this.activeColor,
    required this.disabledColor,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      customBorder: const CircleBorder(),
      child: SizedBox(
        width: 32,
        height: 36,
        child: Center(
          child: HugeIcon(
            icon: icon,
            size: 20,
            color: enabled ? activeColor : disabledColor,
          ),
        ),
      ),
    );
  }
}
