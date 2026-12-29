import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobo_expenses/features/profile/pages/profile_detail_screen.dart';
import '../../../shared/widgets/loaders/app_shimmer.dart';
import 'package:provider/provider.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../../core/providers/logout_view_model.dart';
import '../../../core/services/sign_out_scope.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/profile_provider.dart';
import '../../settings/pages/settings_screen.dart';
import '../../../shared/widgets/action_tile.dart';
import '../../../shared/widgets/connection_status_widget.dart';
import '../widgets/profile_header_card.dart';
import '../widgets/switch_account_widget.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProfileProvider>().initialize();
    });
  }

  Future<void> _pickImageFromSource(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 600,
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      final base64Image = base64Encode(bytes);
      await context.read<ProfileProvider>().updateProfileImage(base64Image);

      if (mounted) {
        CustomSnackbar.show(
          context: context,
          title: 'Success',
          message: 'Profile image updated successfully',
          type: SnackbarType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        CustomSnackbar.show(
          context: context,
          title: 'Error',
          message: 'Failed to update image: $e',
          type: SnackbarType.error,
        );
      }
    }
  }

  void _showImageSourceActionSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      backgroundColor: isDark ? Colors.grey[900] : Colors.white,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[700] : Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          InkWell(
            onTap: () {
              Navigator.pop(context);
              _pickImageFromSource(ImageSource.camera);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedCamera02,
                    size: 24,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  const SizedBox(width: 16),
                  const Text('Take Photo', style: TextStyle(fontSize: 16)),
                ],
              ),
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: isDark ? Colors.grey[800] : Colors.grey[200],
          ),
          InkWell(
            onTap: () {
              Navigator.pop(context);
              _pickImageFromSource(ImageSource.gallery);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedImageCrop,
                    size: 24,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  const SizedBox(width: 16),
                  const Text(
                    'Choose from Gallery',
                    style: TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    double rs(double size) {
      final w = MediaQuery.of(context).size.width;
      final scale = (w / 390.0).clamp(0.85, 1.2);
      return size * scale;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Configuration',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
            fontSize: rs(22),
          ),
        ),
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
      ),
      backgroundColor: isDark ? Colors.grey[900] : Colors.white,
      body: Consumer<ProfileProvider>(
        builder: (context, provider, child) {
          /// Do not show shimmer when offline
          if (provider.isLoading && provider.hasInternet) {
            return _buildLoadingShimmer();
          }

          // Signing out clears the profile and the fetch that follows fails,
          // which would flash "Server Unreachable" and Retry behind the
          // logout dialog. The screen is about to be replaced, so hold the
          // loading state until it is.
          if (SignOutScope.isSigningOut) {
            return _buildLoadingShimmer();
          }

          if (provider.userData == null) {
            return ConnectionStatusWidget(
              serverUnreachable: true,
              onRetry: () => provider.fetchUserProfile(),
            );
          }

          return RefreshIndicator(
            onRefresh: () => provider.fetchUserProfile(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  ProfileHeaderCard(
                    name:
                        provider.userData!['name']?.toString() ??
                        'Unknown User',
                    email: provider.normalizeForEdit(
                      provider.userData!['email'],
                    ),
                    jobFunction: provider.normalizeForEdit(
                      provider.userData!['function'],
                    ),
                    avatar: provider.userAvatar,
                    onCameraPressed: _showImageSourceActionSheet,
                    showCameraButton: false,

                    /// Hide camera button for now
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ProfileDetailScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  _buildQuickActionsSection(context),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQuickActionsSection(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      // Clipped, with a transparent Material below, so the rows' ripples show
      // over the card's fill and stay inside its corners.
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        // grey[850] over the page's grey[900] in dark mode, so the list has an
        // edge instead of reading as bare rows on the background.
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.grey[850]! : Colors.grey[200]!,
          width: 0.5,
        ),
        boxShadow: const [AppShadows.cardShadow],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            ActionTile(
              title: 'Settings',
              subtitle: 'App preferences and sync options',
              icon: HugeIcons.strokeRoundedSettings01,
              onTap: () async {
                try {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SettingsScreen(),
                    ),
                  );
                } catch (_) {}
              },
            ),
            Divider(
              height: 1,
              color: isDark ? Colors.grey[800] : Colors.grey[200],
            ),
            const SwitchAccountWidget(),
            Divider(
              height: 1,
              color: isDark ? Colors.grey[800] : Colors.grey[200],
            ),

            /// Scope a local provider to guarantee availability even after hot-reload
            Builder(
              builder: (outerCtx) => ChangeNotifierProvider<LogoutViewModel>(
                create: (_) => LogoutViewModel(),
                child: Builder(
                  builder: (ctx) => ActionTile(
                    title: 'Logout',
                    subtitle: 'Sign out from this device',
                    icon: HugeIcons.strokeRoundedLogout01,
                    // Red on the icon and title, so the one row that ends the
                    // session stands out from the rest (a lighter red in dark
                    // mode, where it has to read on the dark card).
                    accentColor: isDark
                        ? const Color(0xFFEF5350)
                        : const Color(0xFFE53935),
                    trailing: const SizedBox.shrink(),
                    onTap: () => ctx.read<LogoutViewModel>().confirmLogout(ctx),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Skeleton mirroring the loaded screen: header card (90px avatar block,
  /// name/email/job lines) followed by the Settings / Switch account / Logout
  /// action card.
  Widget _buildLoadingShimmer() {
    Widget actionTile() => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          ShimmerBox(
            height: 40,
            width: 40,
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerLine(width: 110, height: 15),
                SizedBox(height: 7),
                ShimmerLine(width: 200, height: 12),
              ],
            ),
          ),
          SizedBox(width: 12),
          ShimmerBox(
            height: 18,
            width: 18,
            borderRadius: BorderRadius.all(Radius.circular(5)),
          ),
        ],
      ),
    );

    final colors = AppShimmerColors.of(context);
    final divider = Divider(height: 1, color: colors.border);

    return AppShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),

            /// Header card (margin 20, padding 12, radius 12)
            ShimmerCard(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.all(12),
              borderRadius: BorderRadius.circular(12),
              child: Row(
                children: const [
                  SizedBox(
                    width: 90,
                    height: 90,
                    child: Center(child: ShimmerCircle(size: 72)),
                  ),
                  SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ShimmerLine(width: 160, height: 18),
                        SizedBox(height: 8),
                        ShimmerLine(width: 190, height: 13),
                        SizedBox(height: 8),
                        ShimmerLine(width: 110, height: 12),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            /// Quick actions (margin h20, radius 12, three tiles + dividers)
            ShimmerCard(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: EdgeInsets.zero,
              borderRadius: BorderRadius.circular(12),
              child: Column(
                children: [
                  actionTile(),
                  divider,
                  actionTile(),
                  divider,
                  actionTile(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
