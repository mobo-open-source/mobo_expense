import 'package:flutter/material.dart';
import 'package:flutter_snake_navigationbar/flutter_snake_navigationbar.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/constants/constants.dart';

/// The app's fixed bottom navigation bar.
///
/// One widget for both the Home screen and the startup screen that precedes
/// it, so the bar is on screen from the first frame and does not change when
/// Home takes over.
class HomeBottomBar extends StatelessWidget {
  const HomeBottomBar({
    super.key,
    required this.isAdmin,
    required this.currentIndex,
    this.onTap,
  });

  final bool isAdmin;
  final int currentIndex;

  /// Null while the bar is only a placeholder (startup), so taps do nothing.
  final ValueChanged<int>? onTap;

  static BottomNavigationBarItem _item(
    List<List<dynamic>> icon,
    String label,
  ) => BottomNavigationBarItem(
    icon: HugeIcon(icon: icon, size: 23),
    label: label,
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final dashboard = _item(
      HugeIcons.strokeRoundedDashboardSquare02,
      'Dashboard',
    );
    final expense = _item(HugeIcons.strokeRoundedInvoice03, 'Expense');
    final report = _item(HugeIcons.strokeRoundedAnalytics01, 'Report');
    final items = isAdmin
        ? [
            dashboard,
            expense,
            _item(HugeIcons.strokeRoundedValidationApproval, 'Approval'),
            _item(HugeIcons.strokeRoundedPackage, 'Category'),
            report,
          ]
        : [dashboard, expense, report];

    return SnakeNavigationBar.color(
      // Dark mode follows the other mobo apps: the 0xFF1E1E1E surface the
      // Events and Rental cards use, the brand colour for the selected tab
      // (not white), and a muted grey for the rest.
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      elevation: 2,
      unselectedItemColor: isDark ? Colors.grey.shade500 : Colors.grey[800],
      selectedItemColor: MoboColor.redColor,
      snakeViewColor: MoboColor.redColor,
      showSelectedLabels: true,
      currentIndex: currentIndex.clamp(0, items.length - 1),
      showUnselectedLabels: true,
      onTap: onTap ?? (_) {},
      snakeShape: SnakeShape.indicator,
      selectedLabelStyle: GoogleFonts.montserrat(
        fontSize: 11,
        fontWeight: FontWeight.w500,
      ),
      unselectedLabelStyle: GoogleFonts.montserrat(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: isDark ? Colors.grey.shade500 : Colors.black,
      ),
      items: items,
    );
  }
}
