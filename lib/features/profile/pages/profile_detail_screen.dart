import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/profile_provider.dart';
import '../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../../shared/widgets/forms/custom_text_field.dart';
import '../../../shared/widgets/forms/custom_dropdown_field.dart';
import '../../../shared/widgets/dialogs/data_loss_warning_dialog.dart';
import '../../../shared/widgets/images/full_image_screen.dart';
import '../../../shared/widgets/loaders/list_shimmer.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/haptics_service.dart';

class ProfileDetailScreen extends StatefulWidget {
  const ProfileDetailScreen({super.key});

  @override
  State<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

class _ProfileDetailScreenState extends State<ProfileDetailScreen> {
  bool _isEditMode = false;
  bool _isSaving = false;
  bool _isSavingImage = false;
  bool _saveSuccess = false;
  File? _pickedImageFile;
  String? _pickedImageBase64;
  final ImagePicker _picker = ImagePicker();

  /// Removed local connectivity tracking; we rely on ProfileProvider.hasInternet

  /// Form key for validation
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  /// Text controllers for editable fields
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _websiteController = TextEditingController();
  final TextEditingController _functionController = TextEditingController();

  /// Related company state
  int? _relatedCompanyId;
  String? _relatedCompanyName;

  /// Responsive scaler: baseline iPhone 12 width (390)
  double _rs(BuildContext context, double size) {
    final w = MediaQuery.of(context).size.width;
    final scale = (w / 390.0).clamp(0.85, 1.2);
    return size * scale;
  }

  /// Held so the listener added in [initState] can be removed in [dispose]
  /// without reaching for a context that is already going away.
  ProfileProvider? _profile;

  @override
  void initState() {
    super.initState();
    _profile = context.read<ProfileProvider>()..addListener(_onProfileChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateControllers();
      _loadRelatedCompany();
    });
  }

  // There is deliberately no `didChangeDependencies` here. It used to refill
  // every field from the saved profile, and Flutter calls it whenever anything
  // this State depends on changes — `build` reads `MediaQuery` through `_rs`,
  // and opening or closing the keyboard changes `MediaQuery`. So closing the
  // keyboard (or pressing Enter, which closes it) silently put the previous
  // value back over whatever had just been typed.

  /// Refills the fields when the saved profile itself changes — the first load,
  /// a refresh, a switch of account — but never while the user is editing, so
  /// a pull-to-refresh or a background sync cannot overwrite what they typed.
  void _onProfileChanged() {
    if (!mounted || _isEditMode || _isSaving) return;
    _updateControllers();
  }

  @override
  void dispose() {
    _profile?.removeListener(_onProfileChanged);
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _mobileController.dispose();
    _websiteController.dispose();
    _functionController.dispose();
    super.dispose();
  }

  /// Connectivity is managed by ProfileProvider.hasInternet

  String _normalizeForEdit(dynamic value) {
    if (value == null) return '';
    if (value is bool) return value ? 'true' : '';
    final s = value.toString().trim();
    if (s.isEmpty) return '';
    if (s.toLowerCase() == 'false') return '';
    return s;
  }

  /// Puts the saved profile into the edit fields.
  ///
  /// Only a field whose text actually differs is touched: assigning the same
  /// text to a controller still resets its cursor and selection, and a refresh
  /// that changed nothing should not do that.
  void _updateControllers() {
    final userData = _profile?.userData;
    if (userData == null) return;

    void seed(TextEditingController controller, String field) {
      final text = _normalizeForEdit(userData[field]);
      if (controller.text != text) controller.text = text;
    }

    seed(_nameController, 'name');
    seed(_emailController, 'email');
    seed(_phoneController, 'phone');
    seed(_mobileController, 'mobile');
    seed(_websiteController, 'website');
    seed(_functionController, 'function');
  }

  Future<void> _loadRelatedCompany() async {
    final provider = context.read<ProfileProvider>();
    final company = await provider.loadRelatedCompany();
    if (mounted && company != null) {
      setState(() {
        _relatedCompanyId = company['id'] as int?;
        _relatedCompanyName = company['name'] as String?;
      });
    }
  }

  void _cancelEdit() {
    _updateControllers();
    setState(() => _isEditMode = false);
  }

  Future<void> _pickImageFromSource(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 600,
      );
      if (picked == null || !mounted) return;

      setState(() => _pickedImageFile = File(picked.path));
      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      setState(() => _pickedImageBase64 = base64Encode(bytes));

      final saved = await _saveImage();
      if (saved && mounted) {
        if (HapticsService.isSupported) {
          await HapticsService.success();
        }
        CustomSnackbar.showSuccess(context, 'Image updated successfully');
      }
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(context, 'Failed to update image: $e');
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
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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

  /// Whether the picture actually reached the server.
  ///
  /// The write throws now instead of being queued offline, so the caller has
  /// to know: reporting "Image updated successfully" after a refusal is how a
  /// picture that never left the phone looked saved.
  Future<bool> _saveImage() async {
    if (_pickedImageBase64 == null || !mounted) return false;

    if (_isSavingImage) return false;

    // The loading state lives on the camera badge that started this.
    setState(() => _isSavingImage = true);
    String? saveError;
    try {
      final provider = context.read<ProfileProvider>();
      await provider.updateProfileImage(_pickedImageBase64!);
    } catch (e) {
      saveError = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => _isSavingImage = false);
    }
    if (!mounted) return saveError == null;

    if (saveError != null) {
      CustomSnackbar.showError(context, 'Failed to update image: $saveError');
      return false;
    }
    return true;
  }

  Future<void> _saveAllChanges() async {
    if (!_formKey.currentState!.validate()) {
      CustomSnackbar.showError(
        context,
        'Please fix the validation errors before saving',
      );
      return;
    }

    if (_isSaving) return;
    setState(() => _isSaving = true);

    bool isSuccess = false;
    String? saveError;

    try {
      final provider = context.read<ProfileProvider>();
      final userData = provider.userData!;

      // Which model each field belongs to is the provider's call, not the
      // screen's: it depends on the connected release and, for phone and
      // mobile, on this server's schema. See ProfileProvider.saveProfileEdits.
      final changes = <String, dynamic>{};
      _editableFields().forEach((field, controller) {
        final value = controller.text.trim();
        if (value != _normalizeForEdit(userData[field])) {
          changes[field] = value;
        }
      });

      await provider.saveProfileEdits(changes);

      isSuccess = true;
      _saveSuccess = true;
      // The provider refreshed its data while this was still in edit mode, so
      // the listener skipped it; the fields are brought in line here, once.
      _updateControllers();
      setState(() => _isEditMode = false);
    } catch (e) {
      isSuccess = false;
      // Kept so the snackbar can say what the server refused, rather than
      // "Failed to save changes" for every cause.
      saveError = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (!mounted) return;

      /// Clear the in-button loading state first, THEN show the snackbar
      setState(() => _isSaving = false);

      if (isSuccess) {
        if (HapticsService.isSupported) {
          await HapticsService.success();
        }
        CustomSnackbar.showSuccess(context, 'Profile updated successfully');
      } else {
        if (HapticsService.isSupported) {
          await HapticsService.error();
        }
        CustomSnackbar.showError(
          context,
          saveError ?? 'Failed to save changes',
        );
      }
    }
  }

  Future<void> _handleBack() async {
    if (_isEditMode && _hasUnsavedChanges()) {
      final shouldPop = await _showUnsavedChangesDialog();
      if (shouldPop && mounted) {
        Navigator.of(context).pop(_saveSuccess);
      }
      return;
    }
    if (mounted) {
      Navigator.of(context).pop(_saveSuccess);
    }
  }

  /// The text-editable rows currently on screen, keyed by Odoo field name.
  ///
  /// Filtered by availability, so a field this server does not define is
  /// neither diffed for unsaved changes nor sent on save — its controller
  /// still holds seeded text, but no row is showing it.
  Map<String, TextEditingController> _editableFields() {
    final provider = context.read<ProfileProvider>();
    return <String, TextEditingController>{
      'name': _nameController,
      'email': _emailController,
      'phone': _phoneController,
      'mobile': _mobileController,
      'website': _websiteController,
      'function': _functionController,
    }..removeWhere((field, _) => !provider.isProfileFieldAvailable(field));
  }

  bool _hasUnsavedChanges() {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return false;

    // A field the server does not have is never shown, so it can never hold
    // an unsaved change — counting it would warn about edits the user could
    // not have made.
    return _editableFields().entries.any(
      (entry) =>
          entry.value.text.trim() != _normalizeForEdit(userData[entry.key]),
    );
  }

  Future<bool> _showUnsavedChangesDialog() async {
    final result = await DataLossWarningDialog.show(
      context: context,
      title: 'Discard Changes?',
      message:
          'You have unsaved changes that will be lost if you leave this page. Are you sure you want to discard these changes?',
      confirmText: 'Discard',
      cancelText: 'Keep Editing',
    );
    return result ?? false;
  }

  /// Disposes the Edit Address dialog's own controllers once it is actually
  /// gone rather than the moment its `pop()` is requested.
  ///
  /// [Navigator.pop] only starts the dialog route's exit transition; the
  /// `CustomTextField`s bound to these controllers stay mounted and
  /// rebuilding for its duration. Disposing them immediately after `pop()`
  /// used to crash with "A TextEditingController was used after being
  /// disposed" mid fade-out — a full route-transition duration is the
  /// shortest safe margin, since there is no callback for "the popped route
  /// finished leaving".
  void _disposeAddressControllers(List<TextEditingController> controllers) {
    Future.delayed(const Duration(milliseconds: 400), () {
      for (final controller in controllers) {
        controller.dispose();
      }
    });
  }

  void _showEditAddressDialog() {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    final streetController = TextEditingController(
      text: _normalizeForEdit(userData['street']),
    );
    final street2Controller = TextEditingController(
      text: _normalizeForEdit(userData['street2']),
    );
    final cityController = TextEditingController(
      text: _normalizeForEdit(userData['city']),
    );
    final zipController = TextEditingController(
      text: _normalizeForEdit(userData['zip']),
    );

    int? selectedCountryId =
        userData['country_id'] is List &&
            userData['country_id'].isNotEmpty &&
            userData['country_id'][0] != null
        ? userData['country_id'][0] as int
        : null;
    int? selectedStateId =
        userData['state_id'] is List &&
            userData['state_id'].isNotEmpty &&
            userData['state_id'][0] != null
        ? userData['state_id'][0] as int
        : null;

    final rootContext = context;
    var addressSaving = false;

    // Kicked off before the dialog opens rather than from inside its builder:
    // loadStates notifies its listeners synchronously, and doing that mid-build
    // throws "setState() called during build" and leaves the dropdown stuck on
    // "Loading..." because the failed notification never reaches it.
    if (selectedCountryId != null &&
        provider.states.isEmpty &&
        !provider.isLoadingStates) {
      provider.loadStates(selectedCountryId);
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      // Consumer, not the captured read: the dialog is its own route, so
      // without this it never rebuilds and the country/state lists stay on
      // whatever they held the moment it opened.
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Consumer<ProfileProvider>(
          builder: (context, provider, _) {
            return PopScope(
              canPop: !addressSaving,
              child: AlertDialog(
                backgroundColor: isDark ? Colors.grey[850] : Colors.white,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: Text(
                  'Edit Address',
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                content: SingleChildScrollView(
                  child: SizedBox(
                    width: 400,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Each input is offered only where the server defines the
                        // field behind it, matching the rows on the screen itself.
                        if (provider.isProfileFieldAvailable('street')) ...[
                          CustomTextField(
                            controller: streetController,
                            labelText: 'Street Address',
                            hintText: 'Enter street address',
                            isDark: isDark,
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? 'This field is required'
                                : null,
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (provider.isProfileFieldAvailable('street2')) ...[
                          CustomTextField(
                            controller: street2Controller,
                            labelText: 'Street Address 2',
                            hintText: 'Apartment, suite, etc. (optional)',
                            isDark: isDark,
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (provider.isProfileFieldAvailable('city')) ...[
                          CustomTextField(
                            controller: cityController,
                            labelText: 'City',
                            hintText: 'Enter city',
                            isDark: isDark,
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (provider.isProfileFieldAvailable('zip')) ...[
                          CustomTextField(
                            controller: zipController,
                            labelText: 'ZIP Code',
                            hintText: 'Enter ZIP code',
                            isDark: isDark,
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (provider.isProfileFieldAvailable('country_id')) ...[
                          _buildCountryDropdown(
                            selectedCountryId: selectedCountryId,
                            countries: provider.countries,
                            isLoading: provider.isLoadingCountries,
                            isDark: isDark,
                            theme: theme,
                            onChanged: (countryId) {
                              setDialogState(() {
                                selectedCountryId = countryId;
                                selectedStateId = null;
                              });
                              if (countryId != null) {
                                provider.loadStates(countryId);
                              }
                            },
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (provider.isProfileFieldAvailable('state_id'))
                          _buildStateDropdown(
                            selectedStateId: selectedStateId,
                            states: provider.states,
                            isLoading: provider.isLoadingStates,
                            isDark: isDark,
                            theme: theme,
                            enabled: selectedCountryId != null,
                            onChanged: (stateId) {
                              setDialogState(() => selectedStateId = stateId);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: addressSaving
                        ? null
                        : () {
                            Navigator.pop(context);
                            // pop() only starts the dialog's exit transition — these
                            // fields stay mounted and animating for it, so disposing
                            // their controllers here crashes them mid-fade. Deferred
                            // past that, same as the Save handler below.
                            _disposeAddressControllers([
                              streetController,
                              street2Controller,
                              cityController,
                              zipController,
                            ]);
                          },
                    style: TextButton.styleFrom(
                      foregroundColor: isDark
                          ? Colors.grey[400]
                          : Colors.grey[700],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: addressSaving
                        ? null
                        : () async {
                            final hasStreet = provider.isProfileFieldAvailable(
                              'street',
                            );
                            if (hasStreet &&
                                streetController.text.trim().isEmpty) {
                              CustomSnackbar.showError(
                                context,
                                'Street address is required',
                              );
                              return;
                            }
                            // The whole address is written as one payload, so a field
                            // the server does not define has to be left out rather than
                            // sent as false — Odoo rejects the entire write for one
                            // unrecognized name.
                            final addressData = <String, dynamic>{
                              if (hasStreet)
                                'street': streetController.text.trim(),
                              if (provider.isProfileFieldAvailable('street2'))
                                'street2': street2Controller.text.trim().isEmpty
                                    ? false
                                    : street2Controller.text.trim(),
                              if (provider.isProfileFieldAvailable('city'))
                                'city': cityController.text.trim().isEmpty
                                    ? false
                                    : cityController.text.trim(),
                              if (provider.isProfileFieldAvailable('zip'))
                                'zip': zipController.text.trim().isEmpty
                                    ? false
                                    : zipController.text.trim(),
                              if (provider.isProfileFieldAvailable(
                                'country_id',
                              ))
                                'country_id': selectedCountryId ?? false,
                              if (provider.isProfileFieldAvailable('state_id'))
                                'state_id': selectedStateId ?? false,
                            };

                            // The dialog stays open with Save in its loading state while
                            // the write runs, then closes either way so the snackbar
                            // is not hidden under it.
                            setDialogState(() => addressSaving = true);
                            Object? saveError;
                            try {
                              await provider.updateAddressFields(addressData);
                            } catch (e) {
                              saveError = e;
                            }

                            if (context.mounted) Navigator.of(context).pop();

                            // Same reason as Cancel: the dialog (and the
                            // CustomTextFields reading these controllers) is still
                            // animating out, not gone yet, so disposal has to wait for
                            // that to finish.
                            _disposeAddressControllers([
                              streetController,
                              street2Controller,
                              cityController,
                              zipController,
                            ]);

                            if (!rootContext.mounted) return;
                            if (saveError == null) {
                              CustomSnackbar.showSuccess(
                                rootContext,
                                'Address updated successfully',
                              );
                            } else {
                              CustomSnackbar.showError(
                                rootContext,
                                'Failed to update address: $saveError',
                              );
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.primaryColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: addressSaving
                          ? theme.primaryColor
                          : null,
                      disabledForegroundColor: addressSaving
                          ? Colors.white
                          : null,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: addressSaving
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LoadingAnimationWidget.staggeredDotsWave(
                                color: Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'Saving...',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          )
                        : const Text('Save'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCountryDropdown({
    required int? selectedCountryId,
    required List<Map<String, dynamic>> countries,
    required bool isLoading,
    required bool isDark,
    required ThemeData theme,
    required Function(int?) onChanged,
  }) {
    final validCountryIds = countries.map((c) => c['id']).toSet();
    final safeSelectedCountryId =
        selectedCountryId != null && validCountryIds.contains(selectedCountryId)
        ? selectedCountryId
        : null;

    final stringItems = isLoading
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('Loading...'),
            ),
          ]
        : [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select Country',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
            ...countries.map(
              (country) => DropdownMenuItem<String>(
                value: country['id'].toString(),
                child: Text(country['name']),
              ),
            ),
          ];

    return CustomDropdownField(
      value: safeSelectedCountryId?.toString(),
      labelText: 'Country',
      hintText: 'Select Country',
      isDark: isDark,
      items: stringItems,
      onChanged: isLoading
          ? null
          : (value) => onChanged(value != null ? int.tryParse(value) : null),
      validator: (value) => value == null ? 'Please select a country' : null,
    );
  }

  Widget _buildStateDropdown({
    required int? selectedStateId,
    required List<Map<String, dynamic>> states,
    required bool isLoading,
    required bool isDark,
    required ThemeData theme,
    required bool enabled,
    required Function(int?) onChanged,
  }) {
    final validStateIds = states.map((s) => s['id']).toSet();
    final safeSelectedStateId =
        selectedStateId != null && validStateIds.contains(selectedStateId)
        ? selectedStateId
        : null;

    final stringItems = !enabled
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select country first',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
          ]
        : isLoading
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('Loading...'),
            ),
          ]
        : [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select State/Province',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
            ...states.map(
              (state) => DropdownMenuItem<String>(
                value: state['id'].toString(),
                child: Text(state['name']),
              ),
            ),
          ];

    return CustomDropdownField(
      value: safeSelectedStateId?.toString(),
      labelText: 'State/Province',
      hintText: enabled
          ? (isLoading ? 'Loading...' : 'Select State/Province')
          : 'Select country first',
      isDark: isDark,
      items: stringItems,
      onChanged: (!enabled || isLoading)
          ? null
          : (value) => onChanged(value != null ? int.tryParse(value) : null),
    );
  }

  Future<void> _showRelatedCompanyPicker() async {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return;

    final partnerId = userData['partner_id'];
    if (partnerId == null || partnerId is! List || partnerId.isEmpty) {
      CustomSnackbar.showError(
        context,
        'Partner record not found for this user',
      );
      return;
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final TextEditingController searchCtrl = TextEditingController();
    List<Map<String, dynamic>> companies = [];
    bool loading = true;

    Future<void> loadCompanies([String q = '']) async {
      try {
        final domain = [
          ['is_company', '=', true],
        ];
        if (q.trim().isNotEmpty) {
          domain.add(['name', 'ilike', q.trim()]);
        }
        final res = await OdooSessionManager.callKwWithCompany({
          'model': 'res.partner',
          'method': 'search_read',
          'args': [domain],
          'kwargs': {
            'fields': ['id', 'name'],
            'limit': 20,
            'order': 'name asc',
          },
        });
        companies = (res as List).cast<Map<String, dynamic>>();
      } catch (e) {
        companies = [];
      } finally {
        loading = false;
      }
    }

    await loadCompanies();
    if (!mounted) return;

    int? savingCompanyId;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlg) {
            return AlertDialog(
              backgroundColor: isDark ? Colors.grey[850] : Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              title: Text(
                'Select Related Company',
                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              ),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: searchCtrl,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search companies...',
                        isDense: true,
                      ),
                      onChanged: (val) async {
                        setDlg(() => loading = true);
                        await loadCompanies(val);
                        if (ctx.mounted) setDlg(() {});
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 320,
                      width: double.infinity,
                      child: loading
                          ? ListShimmer.buildListShimmer(
                              ctx,
                              itemCount: 3,
                              type: ShimmerType.simple,
                            )
                          : companies.isEmpty
                          ? Center(
                              child: Text(
                                'No companies found',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: companies.length,
                              separatorBuilder: (_, __) => Divider(
                                height: .01,
                                thickness: .01,
                                color: isDark
                                    ? Colors.grey[800]
                                    : Colors.grey[200],
                              ),
                              itemBuilder: (ctx, i) {
                                final c = companies[i];
                                final selected = c['id'] == _relatedCompanyId;
                                return ListTile(
                                  dense: true,
                                  title: Text(c['name'] ?? ''),
                                  enabled: savingCompanyId == null,
                                  trailing: savingCompanyId == c['id']
                                      ? LoadingAnimationWidget.staggeredDotsWave(
                                          color: theme.primaryColor,
                                          size: 20,
                                        )
                                      : selected
                                      ? Icon(
                                          Icons.check,
                                          color: theme.primaryColor,
                                          size: 18,
                                        )
                                      : null,
                                  onTap: () async {
                                    if (savingCompanyId != null) return;
                                    final companyId = c['id'] as int?;
                                    setDlg(() => savingCompanyId = companyId);
                                    String? failure;
                                    try {
                                      await provider.updateRelatedCompany(
                                        companyId,
                                      );
                                    } catch (e) {
                                      failure = e.toString();
                                    } finally {
                                      if (ctx.mounted) {
                                        setDlg(() => savingCompanyId = null);
                                      }
                                    }
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                    if (!mounted) return;
                                    if (failure == null) {
                                      setState(() {
                                        _relatedCompanyId = companyId;
                                        _relatedCompanyName = c['name']
                                            ?.toString();
                                      });
                                      CustomSnackbar.showSuccess(
                                        context,
                                        'Related Company updated',
                                      );
                                    } else {
                                      CustomSnackbar.showError(
                                        context,
                                        'Failed to update related company: $failure',
                                      );
                                    }
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: savingCompanyId != null
                      ? null
                      : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// The profile rows this server can actually store, in display order.
  ///
  /// A field the connected Odoo does not define is left out entirely rather
  /// than shown as an empty row: the row would offer an edit whose value the
  /// write path has nowhere to put, so it would be dropped without an error.
  /// Availability is unknown until the first fetch resolves it, and unknown
  /// counts as present — see [ProfileProvider.isProfileFieldAvailable].
  List<Widget> _buildProfileRows(
    BuildContext context,
    ProfileProvider provider,
    Map<String, dynamic> userData,
    bool isEditingDisabled,
  ) {
    final rows = <Widget>[];

    // The gap belongs before each row, so a hidden row takes its spacing with
    // it instead of leaving a double gap behind.
    void add(String field, Widget Function() row, {double gap = 16}) {
      if (!provider.isProfileFieldAvailable(field)) return;
      if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
      rows.add(row());
    }

    add(
      'name',
      () => _buildCustomTextField(
        context,
        'Full Name',
        userData['name']?.toString(),
        HugeIcons.strokeRoundedUserAccount,
        disabled: isEditingDisabled,
        controller: _nameController,
      ),
    );
    add(
      'email',
      () => _buildCustomTextField(
        context,
        'Email',
        userData['email']?.toString(),
        HugeIcons.strokeRoundedMail01,
        disabled: isEditingDisabled,
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        showNonEditableMessage: false,
      ),
    );
    add(
      'phone',
      () => _buildCustomTextField(
        context,
        'Phone',
        userData['phone']?.toString(),
        HugeIcons.strokeRoundedCall02,
        disabled: isEditingDisabled,
        controller: _phoneController,
        keyboardType: TextInputType.phone,
      ),
    );
    add(
      'mobile',
      () => _buildCustomTextField(
        context,
        'Mobile',
        userData['mobile']?.toString(),
        HugeIcons.strokeRoundedSmartPhone01,
        disabled: isEditingDisabled,
        controller: _mobileController,
        keyboardType: TextInputType.phone,
      ),
    );
    add(
      'website',
      () => _buildCustomTextField(
        context,
        'Website',
        userData['website']?.toString(),
        HugeIcons.strokeRoundedWebDesign02,
        disabled: isEditingDisabled,
        controller: _websiteController,
        keyboardType: TextInputType.url,
      ),
    );
    add(
      'function',
      () => _buildCustomTextField(
        context,
        'Job Title',
        userData['function']?.toString(),
        HugeIcons.strokeRoundedWorkHistory,
        disabled: isEditingDisabled,
        controller: _functionController,
      ),
    );
    add(
      'company_id',
      () => _buildCustomTextField(
        context,
        'Company',
        userData['company_id'] is List && userData['company_id'].length > 1
            ? (userData['company_id'][1]?.toString() ?? '')
            : '',
        HugeIcons.strokeRoundedBuilding05,
        disabled: isEditingDisabled,
        showNonEditableMessage: true,
      ),
    );
    add(
      'parent_id',
      () => _buildCustomTextField(
        context,
        'Related Company',
        (_relatedCompanyName ?? ''),
        HugeIcons.strokeRoundedBuilding01,
        disabled: isEditingDisabled,
        onEdit: _isEditMode && !isEditingDisabled
            ? _showRelatedCompanyPicker
            : null,
        showNonEditableMessage: false,
      ),
    );

    // The Address row stands for six separate partner fields, so it earns its
    // place as long as the server still defines at least one of them.
    if (_availableAddressFields(provider).isNotEmpty) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 20));
      rows.add(
        _buildCustomTextField(
          context,
          'Address',
          provider.formatAddress(userData),
          HugeIcons.strokeRoundedLocation05,
          onEdit: _isEditMode && !isEditingDisabled
              ? _showEditAddressDialog
              : null,
          disabled: isEditingDisabled,
        ),
      );
    }

    return rows;
  }

  static const List<String> _addressFields = [
    'street',
    'street2',
    'city',
    'zip',
    'state_id',
    'country_id',
  ];

  List<String> _availableAddressFields(ProfileProvider provider) =>
      _addressFields.where(provider.isProfileFieldAvailable).toList();
  Widget _buildCustomTextField(
    BuildContext context,
    String labelText,
    String? value,
    List<List<dynamic>> icon, {
    VoidCallback? onEdit,
    bool disabled = false,
    TextEditingController? controller,
    TextInputType? keyboardType,
    bool showNonEditableMessage = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayValue =
        (value == null ||
            value.trim().isEmpty ||
            value.trim().toLowerCase() == 'false')
        ? 'Not set'
        : value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          labelText,
          style: TextStyle(
            fontFamily: GoogleFonts.manrope().fontFamily,
            color: isDark ? Colors.white70 : const Color(0xff7F7F7F),
          ),
        ),
        const SizedBox(height: 8),
        _isEditMode && controller != null && !disabled
            ? _buildEditableField(
                context,
                controller,
                keyboardType,
                labelText,
                isDark,
              )
            : _buildDisplayField(
                context,
                displayValue,
                icon,
                isDark,
                onEdit: onEdit,
                labelText: labelText,
                showNonEditableMessage: showNonEditableMessage,
              ),
      ],
    );
  }

  Widget _buildDisplayField(
    BuildContext context,
    String displayValue,
    List<List<dynamic>> icon,
    bool isDark, {
    VoidCallback? onEdit,
    String? labelText,
    bool showNonEditableMessage = false,
  }) {
    return GestureDetector(
      onTap:
          onEdit ??
          (showNonEditableMessage && labelText != null
              ? () {
                  if (mounted) {
                    CustomSnackbar.showInfo(
                      context,
                      '$labelText cannot be modified from this screen',
                    );
                  }
                }
              : null),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: isDark ? const Color(0xFF2A2A2A) : const Color(0xffF8FAFB),
          border: Border.all(color: Colors.transparent, width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              HugeIcon(
                icon: icon,
                color: isDark ? Colors.white70 : Colors.black,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  displayValue,
                  style: TextStyle(
                    fontFamily: GoogleFonts.manrope().fontFamily,
                    color: displayValue == 'Not set'
                        ? (isDark ? Colors.grey[500] : Colors.grey[500])
                        : (isDark ? Colors.white70 : const Color(0xff000000)),
                    fontStyle: displayValue == 'Not set'
                        ? FontStyle.italic
                        : FontStyle.normal,
                    fontSize: 14,
                    height: 1.2,
                    letterSpacing: 0.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditableField(
    BuildContext context,
    TextEditingController controller,
    TextInputType? keyboardType,
    String labelText,
    bool isDark,
  ) {
    return Focus(
      child: Builder(
        builder: (context) {
          final hasFocus = Focus.of(context).hasFocus;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: isDark
                      ? const Color(0xFF2A2A2A)
                      : const Color(0xffF8FAFB),
                  border: Border.all(
                    color: hasFocus
                        ? Theme.of(context).primaryColor
                        : Colors.transparent,
                    width: 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      HugeIcon(
                        icon: _getIconForField(labelText),
                        color: isDark ? Colors.white70 : Colors.black,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: controller,
                          keyboardType: keyboardType,
                          validator: _getValidatorForField(labelText),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          style: TextStyle(
                            fontFamily: GoogleFonts.manrope().fontFamily,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xff000000),
                            fontSize: 14,
                            height: 1.2,
                            letterSpacing: 0.0,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            hintText: controller.text.isEmpty
                                ? 'Enter $labelText'
                                : null,
                            hintStyle: TextStyle(
                              fontFamily: GoogleFonts.manrope().fontFamily,
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey[500],
                              fontStyle: FontStyle.italic,
                              fontSize: 14,
                              height: 1.2,
                              letterSpacing: 0.0,
                            ),
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            errorStyle: const TextStyle(height: 0, fontSize: 0),
                          ),
                          cursorColor: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_getValidatorForField(labelText) != null)
                _buildErrorMessage(controller, labelText, isDark),
            ],
          );
        },
      ),
    );
  }

  List<List<dynamic>> _getIconForField(String labelText) {
    switch (labelText.toLowerCase()) {
      case 'full name':
        return HugeIcons.strokeRoundedUserAccount;
      case 'email':
        return HugeIcons.strokeRoundedMail01;
      case 'phone':
        return HugeIcons.strokeRoundedCall02;
      case 'mobile':
        return HugeIcons.strokeRoundedSmartPhone01;
      case 'website':
        return HugeIcons.strokeRoundedWebDesign02;
      case 'job title':
        return HugeIcons.strokeRoundedWorkHistory;
      default:
        return HugeIcons.strokeRoundedUserAccount;
    }
  }

  String? Function(String?)? _getValidatorForField(String labelText) {
    switch (labelText.toLowerCase()) {
      case 'full name':
        // Odoo requires a name on a partner and a user alike. Without this the
        // form validated cleanly and the blank name went to the server.
        return (value) =>
            (value ?? '').trim().isEmpty ? 'Full name is required' : null;
      case 'email':
        return (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Email is required';
          }
          final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
          if (!emailRegex.hasMatch(value.trim())) {
            return 'Please enter a valid email address';
          }
          return null;
        };
      case 'website':
        return (value) {
          if (value == null || value.trim().isEmpty) return null;
          final urlRegex = RegExp(
            r'^(https?:\/\/)?(www\.)?[a-zA-Z0-9-]+(\.[a-zA-Z]{2,})+(\/.*)?$',
          );
          if (!urlRegex.hasMatch(value.trim())) {
            return 'Please enter a valid website URL';
          }
          return null;
        };
      default:
        return null;
    }
  }

  Widget _buildErrorMessage(
    TextEditingController controller,
    String labelText,
    bool isDark,
  ) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        final validator = _getValidatorForField(labelText);
        final errorMessage = validator?.call(value.text);
        if (errorMessage == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 4, left: 4),
          child: Text(
            errorMessage,
            style: TextStyle(color: Colors.red[400], fontSize: 12),
          ),
        );
      },
    );
  }

  Widget _buildProfileImageSection(
    BuildContext context,
    bool isDark,
    bool isEditingDisabled,
    Uint8List? userAvatar,
  ) {
    Widget photoWidget;
    if (_pickedImageFile != null) {
      photoWidget = ClipOval(
        child: Image.file(
          _pickedImageFile!,
          width: 120,
          height: 120,
          fit: BoxFit.cover,
        ),
      );
    } else if (userAvatar != null) {
      photoWidget = ClipOval(
        child: Image.memory(
          userAvatar,
          width: 120,
          height: 120,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            /// If image decoding fails
            return CircleAvatar(
              radius: 34,
              backgroundColor: isDark ? Colors.grey[700] : Colors.grey[300],
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedUserCircle,
                size: 30,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
            );
          },
        ),
      );
    } else {
      final placeholderColor = isDark ? Colors.grey[700]! : Colors.grey[300]!;
      photoWidget = Container(
        width: 120,
        height: 120,
        decoration: BoxDecoration(
          color: placeholderColor,
          shape: BoxShape.circle,
        ),
        child: HugeIcon(
          icon: HugeIcons.strokeRoundedUserCircle,
          size: 60,
          color: isDark ? Colors.grey[500] : Colors.grey[600],
        ),
      );
    }

    return Center(
      child: Column(
        children: [
          GestureDetector(
            onTap: (!_isEditMode && userAvatar != null)
                ? () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => FullImageScreen(
                          title: 'Profile Photo',
                          imageBytes: userAvatar,
                        ),
                      ),
                    );
                  }
                : null,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? Colors.grey[600]! : Colors.grey[300]!,
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: photoWidget,
                ),
                if (_isEditMode && !isEditingDisabled)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: InkWell(
                      onTap: _isSavingImage
                          ? null
                          : _showImageSourceActionSheet,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Theme.of(context).primaryColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? Colors.grey[900]! : Colors.white,
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: _isSavingImage
                            ? Center(
                                child: LoadingAnimationWidget.staggeredDotsWave(
                                  color: Colors.white,
                                  size: 18,
                                ),
                              )
                            : const HugeIcon(
                                icon: HugeIcons.strokeRoundedCamera02,
                                color: Colors.white,
                                size: 18,
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Consumer<ProfileProvider>(
            builder: (context, provider, child) {
              final userData = provider.userData;
              if (userData != null &&
                  _normalizeForEdit(userData['name']).isNotEmpty) {
                return Text(
                  _normalizeForEdit(userData['name']),
                  style: TextStyle(
                    fontSize: _rs(context, 15),
                    color: isDark ? Colors.grey[400] : Colors.grey[800],
                    letterSpacing: 0.1,
                  ),
                  textAlign: TextAlign.center,
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bool isEditingDisabled = false;

    /// Use class-level _rs(context, size) for responsive text

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (!didPop) {
          await _handleBack();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'Profile Details',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black,
              fontSize: _rs(context, 18),
            ),
          ),
          leading: IconButton(
            onPressed: () async {
              await _handleBack();
            },
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
          actions: [
            if (_isEditMode)
              Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: TextButton(
                  onPressed: _isSaving ? null : _cancelEdit,
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 15,
                      letterSpacing: 0.2,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 0.0),
              child: TextButton(
                key: Key("button"),
                onPressed: isEditingDisabled || _isSaving || _isSavingImage
                    ? null
                    : () {
                        if (_isEditMode) {
                          _saveAllChanges();
                        } else {
                          // Editing starts from the latest saved values, and
                          // from then on nothing refills the fields until the
                          // edit is saved or cancelled.
                          _updateControllers();
                          setState(() {
                            _isEditMode = true;
                          });
                        }
                      },
                child: _isSaving
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LoadingAnimationWidget.staggeredDotsWave(
                            color: isDark
                                ? Colors.white
                                : Theme.of(context).primaryColor,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Saving...',
                            style: TextStyle(
                              fontSize: 15,
                              letterSpacing: 0.2,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : Theme.of(context).primaryColor,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        _isEditMode ? 'Save' : 'Edit',
                        style: TextStyle(
                          fontSize: 15,
                          letterSpacing: 0.2,
                          color: _isEditMode
                              ? (isDark ? Colors.white : Colors.black)
                              : isDark
                              ? Colors.white
                              : Theme.of(context).primaryColor,
                        ),
                      ),
              ),
            ),
          ],
          backgroundColor: isDark ? Colors.grey[900]! : Colors.white,
        ),
        backgroundColor: isDark ? Colors.grey[900]! : Colors.white,
        body: Consumer<ProfileProvider>(
          builder: (context, provider, child) {
            /// Prefer cached data; avoid shimmer when offline
            if (provider.userData == null) {
              if (!provider.hasInternet) {
                /// Offline: no shimmer, show friendly offline placeholder
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 40,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'You are offline. Profile will appear when data is available.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: _rs(context, 13)),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => provider.fetchUserProfile(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (provider.isLoading) {
                return ListShimmer.buildListShimmer(
                  context,
                  itemCount: 1,
                  type: ShimmerType.profile,
                );
              }
              return const Center(child: Text('No profile data available'));
            }

            final userData = provider.userData!;
            return RefreshIndicator(
              onRefresh: () => provider.fetchUserProfile(),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (!provider.hasInternet)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF2A2A2A)
                                : const Color(0xFFFFF3CD),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFFFEEBA),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.wifi_off_rounded,
                                size: 18,
                                color: isDark
                                    ? Colors.white70
                                    : const Color(0xFF856404),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'You are offline. Reconnect to save changes.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF856404),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildProfileImageSection(
                              context,
                              isDark,
                              isEditingDisabled,
                              provider.userAvatar,
                            ),
                            const SizedBox(height: 32),
                            const Text(
                              'Personal Information',
                              style: TextStyle(fontSize: 18),
                            ),
                            const SizedBox(height: 20),
                            ..._buildProfileRows(
                              context,
                              provider,
                              userData,
                              isEditingDisabled,
                            ),
                            const SizedBox(height: 32),
                          ],
                        ),
                      ),
                    ),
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
