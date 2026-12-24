import 'package:flutter/material.dart';
import 'package:mobo_expenses/provider/bottom_nav_provider.dart';
import 'package:mobo_expenses/provider/user_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/constants.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../company/providers/company_provider.dart';
import '../login/pages/server_setup_screen.dart';
import '../profile/providers/profile_provider.dart';
import 'home_screen.dart';
import 'widget/home_bottom_bar.dart';
import '../../shared/widgets/loaders/app_shimmer.dart';
import '../../shared/widgets/loaders/dashboard_skeleton.dart';

class Loading extends StatefulWidget {
  /// The user's role when the caller has already resolved it, which lets the
  /// bottom bar show the right tabs from the first frame. Null falls back to
  /// the role last saved on this device.
  final bool? initialIsAdmin;

  /// False draws the startup frame only, while the caller is still resolving
  /// the session. Flipping it to true on the same widget starts the load
  /// without rebuilding the frame, so nothing flashes between the two.
  final bool startLoading;

  const Loading({super.key, this.initialIsAdmin, this.startLoading = true});

  @override
  State<Loading> createState() => _LoadingState();
}

class _LoadingState extends State<Loading> {
  late bool _cachedAdmin = widget.initialIsAdmin ?? false;

  @override
  void initState() {
    super.initState();
    if (widget.initialIsAdmin == null) {
      SharedPreferences.getInstance().then((prefs) {
        final admin = prefs.getBool(UserProvider.cachedAdminKey) ?? false;
        if (mounted && admin != _cachedAdmin) {
          setState(() => _cachedAdmin = admin);
        }
      });
    }
    if (widget.startLoading) _begin();
  }

  @override
  void didUpdateWidget(Loading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.startLoading && widget.startLoading) {
      final admin = widget.initialIsAdmin;
      if (admin != null && admin != _cachedAdmin) {
        setState(() => _cachedAdmin = admin);
      }
      _begin();
    }
  }

  void _begin() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        initialLoading();
        context.read<CompanyProvider>().initialize();
        // The profile is fetched by initialLoading, which awaits it before it
        // leaves this screen. Kicking off a second one here ran two field
        // discoveries at once over the same caches.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    /// Startup already knows where it is going — the dashboard. This screen
    /// therefore draws the same frame the Home screen will (app bar with the
    /// "Dashboard" title and the fixed bottom bar) around the dashboard
    /// skeleton, so the handoff to Home swaps content only: nothing jumps in
    /// or out, and the skeleton is not replaced by a different one.
    final background = isDark ? Colors.grey[900] : MoboColor.white;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: background,
        title: Text(
          'Dashboard',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        actionsPadding: const EdgeInsets.symmetric(horizontal: 5),
        actions: const [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: ShimmerCircle(size: 30),
          ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: MoboPadding.pagePadding,
        child: const DashboardSkeleton(),
      ),
      // The real, fixed bottom bar, from the first frame. Which tabs exist
      // depends on the role, so it uses the last one this device resolved
      // while the current one is being fetched.
      bottomNavigationBar: HomeBottomBar(
        isAdmin: _cachedAdmin,
        currentIndex: 0,
      ),
    );
  }

  ///initial loading
  initialLoading() async {
    try {
      final userProvider = Provider.of<UserProvider>(context, listen: false);
      final bottomProvider = Provider.of<BottomNavProvider>(
        context,
        listen: false,
      );
      bottomProvider.changeIndex(0);

      // Both callers (startup and login) have just resolved the role from the
      // server and pass it in; asking again only added a round trip to the
      // first load. It is still fetched when nothing was handed over.
      final knownAdmin = widget.initialIsAdmin;
      if (knownAdmin != null) {
        userProvider.setAdmin(knownAdmin);
        UserProvider.rememberRole(knownAdmin);
      } else {
        await userProvider.checkCurrentUserRole();
      }
      if (!mounted) return;

      await context.read<ProfileProvider>().fetchUserProfile();
      if (!mounted) return;

      // No transition: Home draws the same frame, so a fade or slide here
      // would only show up as a flicker.
      Navigator.pushAndRemoveUntil(
        context,
        PageRouteBuilder(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, _, _) => HomeScreen(),
        ),
        (Route<dynamic> route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      CustomSnackbar.showError(
        context,
        ' ${e.toString().split("message:").last.split(",").first.trim()}',
      );

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => ServerSetupScreen()),
        (Route<dynamic> route) => false,
      );
    }
  }
}
