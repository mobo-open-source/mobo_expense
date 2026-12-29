import 'package:flutter/material.dart';

/// The Graph / Pivot / Download capsule shown above every report.
///
/// This was previously copy-pasted into all seven report screens, and had
/// drifted: six of the seven copies hardcoded a white capsule fill, which
/// disappeared into the dark-theme scaffold behind it (and made it near
/// invisible against a genuinely white background too, since the border was
/// the only thing separating the two). Icon set, radius and padding had
/// drifted too. One copy (`company_department.dart`) had accumulated a
/// duplicate "Download" entry from a botched merge of a conditional and
/// unconditional branch. One shared widget removes that whole class of bug.
enum _ReportMenuAction { graph, pivot, download }

class ReportViewDropdown extends StatelessWidget {
  const ReportViewDropdown({
    super.key,
    required this.isGraph,
    required this.onChanged,
    this.showDownload = false,
    this.onDownload,
    this.enabled = true,
  });

  /// True selects Graph, false selects Pivot.
  final bool isGraph;

  /// Called with the newly selected view when Graph or Pivot is picked.
  /// Never called for Download — that goes through [onDownload] instead.
  final ValueChanged<bool> onChanged;

  /// Whether the Download entry appears at all. Callers hide it while there
  /// is no data to export.
  final bool showDownload;
  final VoidCallback? onDownload;

  /// Disables the whole control, e.g. while the report is loading.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selected = isGraph
        ? _ReportMenuAction.graph
        : _ReportMenuAction.pivot;

    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          // One level lighter than the scaffold (`grey[900]`) so the capsule
          // actually reads as a surface in dark mode, rather than the border
          // being the only thing that separates it from the page.
          color: isDark ? Colors.grey[850] : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.white24 : Colors.grey.shade300,
          ),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<_ReportMenuAction>(
            value: selected,
            isDense: true,
            dropdownColor: isDark ? Colors.grey[850] : Colors.white,
            borderRadius: BorderRadius.circular(12),
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
            items: [
              _item(
                _ReportMenuAction.graph,
                Icons.bar_chart_rounded,
                'Graph',
                isDark,
              ),
              _item(
                _ReportMenuAction.pivot,
                Icons.table_chart_rounded,
                'Pivot',
                isDark,
              ),
              if (showDownload)
                _item(
                  _ReportMenuAction.download,
                  Icons.download_rounded,
                  'Download',
                  isDark,
                ),
            ],
            onChanged: enabled
                ? (value) {
                    if (value == null) return;
                    if (value == _ReportMenuAction.download) {
                      onDownload?.call();
                      return;
                    }
                    onChanged(value == _ReportMenuAction.graph);
                  }
                : null,
          ),
        ),
      ),
    );
  }

  DropdownMenuItem<_ReportMenuAction> _item(
    _ReportMenuAction value,
    IconData icon,
    String label,
    bool isDark,
  ) {
    return DropdownMenuItem(
      value: value,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: isDark ? Colors.white70 : Colors.black54),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
