import 'dart:convert';
import 'dart:typed_data';
import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import '../../../../shared/widgets/forms/mobo_select_field.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/constants.dart';
import '../../../../core/utils/amount.dart';
import '../../../../core/utils/show_back_dialog.dart';
import '../../../../core/widgets/custom_card_h.dart';
import '../../../../shared/widgets/forms/mobo_field_shell.dart';
import '../../../../core/widgets/submit_button.dart';
import '../../../../model/categories_full.dart';
import '../../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../home_screen.dart';
import '../../../../shared/widgets/forms/mobo_text_field.dart';

class EditCategoryScreen extends StatefulWidget {
  final CategoriesFullModel category;

  const EditCategoryScreen({super.key, required this.category});

  @override
  State<EditCategoryScreen> createState() => _EditCategoryScreenState();
}

class _EditCategoryScreenState extends State<EditCategoryScreen> {
  final _formKey = GlobalKey<FormState>();

  final nameController = TextEditingController();
  final codeController = TextEditingController();
  final costController = TextEditingController();
  final saleController = TextEditingController();
  final descriptionController = TextEditingController();

  /// The image as it was loaded. The form is "edited" while [selectedImage] is
  /// not this very object, so an image that never decoded — `imageBytes` is
  /// null for those even though the server has one — is left alone rather
  /// than written back as "no image".
  late final Uint8List? _originalImage;
  Uint8List? selectedImage;

  int? selectedCategoryId;

  /// Taxes by id, seeded from the category itself. The options come from a
  /// list that loads afterwards, and a selection built from that list was
  /// empty until it did — so saving early removed every tax from the category.
  late List<int> selectedTaxIds;
  late final List<int> _originalTaxIds;

  /// False until the parent categories and taxes the fields offer have loaded.
  bool _optionsLoaded = false;

  /// True from the moment Update is accepted until the attempt is over, so a
  /// second tap cannot start a second write.
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    final cat = widget.category;
    nameController.text = cat.name;
    codeController.text = cat.defaultCode;
    costController.text = cat.standardPrice.toString();
    saleController.text = cat.listPrice.toString();
    descriptionController.text = cat.description;

    selectedCategoryId = cat.categId;
    _originalImage = cat.imageBytes;
    selectedImage = _originalImage;

    _originalTaxIds = _sortedIds(cat.taxId?.whereType<int>() ?? const <int>[]);
    selectedTaxIds = List<int>.of(_originalTaxIds);

    // Added after the values are set, so seeding the fields is not an edit.
    for (final controller in [
      nameController,
      codeController,
      costController,
      saleController,
      descriptionController,
    ]) {
      controller.addListener(_onFieldChanged);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOptions());
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  /// Loads what the Parent Category and Tax fields offer. Always finishes, so
  /// the fields never stay as skeletons.
  Future<void> _loadOptions() async {
    final commonProvider = context.read<CommonProvider>();
    try {
      await commonProvider.gettingProductCategory();
      await commonProvider.getFullTaxWithoutCompany();
    } catch (_) {
    } finally {
      if (mounted) setState(() => _optionsLoaded = true);
    }
  }

  static List<int> _sortedIds(Iterable<int> ids) =>
      ids.toSet().toList()..sort();

  @override
  void dispose() {
    nameController.dispose();
    codeController.dispose();
    costController.dispose();
    saleController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  Future<void> pickImage() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (image != null) {
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() => selectedImage = bytes);
    }
  }

  // ---- what has been edited, and whether it can be saved

  bool get _imageChanged => !identical(selectedImage, _originalImage);

  /// An empty price is zero, as it always was; anything else has to be a
  /// number. `tryParse(...) ?? 0` used to turn "abc" into zero and save it.
  bool _priceOk(TextEditingController controller) =>
      controller.text.trim().isEmpty || parseAmount(controller.text) != null;

  /// The required field is filled and nothing unreadable is in a price.
  bool get _isValid =>
      nameController.text.trim().isNotEmpty &&
      _priceOk(costController) &&
      _priceOk(saleController);

  /// Only the fields that differ from the category as it was loaded.
  ///
  /// Everything used to be written back on every save, which is how an image
  /// or taxes that had not loaded were quietly replaced with nothing. The
  /// image is not in here — encoding it is costly and it is judged by
  /// [_imageChanged] instead.
  Map<String, dynamic> _fieldChanges() {
    final cat = widget.category;
    final changes = <String, dynamic>{};

    final name = nameController.text.trim();
    if (name != cat.name.trim()) changes['name'] = name;

    final code = codeController.text.trim();
    if (code != cat.defaultCode.trim()) changes['default_code'] = code;

    final cost = parseAmount(costController.text) ?? 0;
    if (cost != cat.standardPrice) changes['standard_price'] = cost;

    final sale = parseAmount(saleController.text) ?? 0;
    if (sale != cat.listPrice) changes['lst_price'] = sale;

    final description = descriptionController.text.trim();
    if (description != cat.description.trim()) {
      changes['description'] = description;
    }

    // A product category is required in Odoo, so there is no "none" to send.
    if (selectedCategoryId != null && selectedCategoryId != cat.categId) {
      changes['categ_id'] = selectedCategoryId;
    }

    if (!listEquals(_sortedIds(selectedTaxIds), _originalTaxIds)) {
      changes['supplier_taxes_id'] = [
        [6, 0, _sortedIds(selectedTaxIds)],
      ];
    }

    return changes;
  }

  bool get _isEdited => _imageChanged || _fieldChanges().isNotEmpty;

  /// Asks before leaving a form that has been changed. True to leave.
  Future<bool> _confirmDiscard() {
    return showBackDialog(
      context,
      title: 'Discard changes?',
      subtitle:
          "You have unsaved changes that will be lost if you leave this page. "
          "Are you sure you want to discard them?",
      leftButtonName: "Stay",
      rightButtonName: "Leave",
      function: () {
        Navigator.pop(context, true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final commonProvider = context.watch<CommonProvider>();

    // Live: the button follows the form, so it is only lit for a category
    // that has been changed and can be saved as it stands.
    final canSave = _isEdited && _isValid && !_saving;

    return PopScope(
      canPop: !_isEdited || _saving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        final leave = await _confirmDiscard();
        if (leave && context.mounted) Navigator.of(context).pop(result);
      },
      child: Scaffold(
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
        appBar: AppBar(
          backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
          elevation: 0,
          title: Text(
            "Edit Category",
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontWeight: FontWeight.w600,
            ),
          ),
          leading: IconButton(
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: isDark ? Colors.white : Colors.black,
            ),
            // Through the same gate as the system back button.
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  /// CATEGORY INFO
                  customCardWithHeading(
                    "Category Information",
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MoboTextField(
                          controller: nameController,
                          label: "Name",
                          isRequired: true,
                          hintText: "Category Name",
                          validator: MoboValidators.required('Name'),
                        ),
                        const SizedBox(height: 10),

                        MoboTextField(
                          controller: codeController,
                          label: "Internal Code",
                          hintText: "Eg:PDR,EXR..",
                        ),

                        const SizedBox(height: 10),

                        !_optionsLoaded || commonProvider.productCategoryLoading
                            ? const _SelectFieldSkeleton()
                            : MoboSingleSelectField<int>(
                                label: 'Parent Category',
                                hintText: 'Select Parent Category',
                                panelTitle: 'Select Parent Category',
                                // A category always has a parent in Odoo, so it
                                // can be changed but not emptied.
                                allowClear: false,
                                searchable:
                                    commonProvider.productCategory.length > 6,
                                options: commonProvider.productCategory
                                    .map(
                                      (cat) => MoboSelectOption<int>(
                                        value: cat['id'] as int,
                                        label: (cat['display_name'] ?? '')
                                            .toString(),
                                      ),
                                    )
                                    .toList(),
                                selected: selectedCategoryId,
                                onChanged: (id) {
                                  if (id == null) return;
                                  setState(() => selectedCategoryId = id);
                                },
                              ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  /// PRICING
                  customCardWithHeading(
                    "Pricing",
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MoboTextField(
                          controller: costController,
                          label: "Cost Price",
                          hintText: "Cost Price",
                          validator: MoboValidators.optionalNumber(),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                        const SizedBox(height: 10),

                        MoboTextField(
                          controller: saleController,
                          label: "Sale Prices",
                          hintText: "Sale Price",
                          validator: MoboValidators.optionalNumber(),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                        const SizedBox(height: 10),

                        !_optionsLoaded || commonProvider.gettingfulltaxloading
                            ? const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MoboFieldLabel('Sale Tax'),
                                  ShimmerBox(
                                    height: 50,
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(12),
                                    ),
                                  ),
                                ],
                              )
                            : MoboMultiSelectField<int>(
                                label: 'Sale Tax',
                                hintText: 'Select Tax',
                                panelTitle: 'Select Tax',
                                searchable:
                                    commonProvider
                                        .totalTaxWithoutCompany
                                        .length >
                                    6,
                                options: commonProvider.totalTaxWithoutCompany
                                    .map(
                                      (tax) => MoboSelectOption<int>(
                                        value: tax.id,
                                        label: tax.name ?? '',
                                      ),
                                    )
                                    .toList(),
                                selected: selectedTaxIds,
                                onChanged: (ids) {
                                  // A tax the list does not offer cannot be
                                  // un-ticked here, so it is not dropped.
                                  final offered = commonProvider
                                      .totalTaxWithoutCompany
                                      .map((tax) => tax.id)
                                      .toSet();
                                  final unseen = _originalTaxIds.where(
                                    (id) => !offered.contains(id),
                                  );
                                  setState(
                                    () => selectedTaxIds = _sortedIds([
                                      ...ids,
                                      ...unseen,
                                    ]),
                                  );
                                },
                              ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  /// IMAGE
                  customCardWithHeading(
                    "Other Information",
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const MoboFieldLabel("Category Image (optional)"),
                        GestureDetector(
                          onTap: pickImage,
                          child: Container(
                            height: 140,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.grey[800]
                                  : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                              image: selectedImage != null
                                  ? DecorationImage(
                                      image: MemoryImage(selectedImage!),
                                      fit: BoxFit.fitHeight,
                                    )
                                  : null,
                            ),
                            child: selectedImage == null
                                ? Center(
                                    child: Text(
                                      "Tap to add image",
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                      ),
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        if (selectedImage != null)
                          TextButton(
                            onPressed: () =>
                                setState(() => selectedImage = null),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                HugeIcon(
                                  icon: HugeIcons.strokeRoundedDelete02,
                                  color: MoboColor.redColor,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  "Remove Image",
                                  style: TextStyle(color: MoboColor.redColor),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 10),
                        MoboTextField(
                          controller: descriptionController,
                          label: "Guideline(optional)",
                          maxLines: 4,
                          hintText: "eg:hotels:only week days..",
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Pinned under the form rather than scrolled with it, so Update is
        // always on screen however long the form is.
        bottomNavigationBar: Container(
          color: isDark ? Colors.grey[900] : MoboColor.white,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: submitButton(
                title: "Update Category",
                color: MoboColor.redColor,
                onclick: canSave ? _submit : null,
                isLoading: _saving,
                loadingLabel: 'Updating category...',
              ),
            ),
          ),
        ),
      ),
    );
  }

  ///submit function
  Future<void> _submit() async {
    if (_saving) return;

    if (!(_formKey.currentState?.validate() ?? false) || !_isValid) {
      CustomSnackbar.showWarning(context, "Please fill required fields");
      return;
    }

    final changes = _fieldChanges();
    if (_imageChanged) {
      changes['image_1920'] = selectedImage == null
          ? false
          : base64Encode(selectedImage!);
    }
    if (changes.isEmpty) return;

    setState(() => _saving = true);

    try {
      final commonProvider = context.read<CommonProvider>();

      // The save button shows the loading state for the write and the
      // refresh, and clears in `finally` however they end.
      final saved = await commonProvider.updateCategory(
        id: widget.category.id,
        data: changes,
      );

      // Already saved, so a failed refresh must not turn it into a failure.
      if (saved) {
        try {
          await commonProvider.getAllCategory(reset: true);
        } catch (_) {}
      }

      if (!mounted) return;

      if (!saved) {
        CustomSnackbar.showError(
          context,
          "Could not update the category. Please try again.",
        );
        return;
      }

      CustomSnackbar.showSuccess(context, "Category updated successfully");

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => HomeScreen()),
        (_) => false,
      );
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(
          context,
          "Could not update the category. Please try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

/// Skeleton for a labelled single-select field (label line + input box).
class _SelectFieldSkeleton extends StatelessWidget {
  const _SelectFieldSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppShimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerLine(width: 110, height: 13),
          SizedBox(height: 6),
          ShimmerBox(
            height: 50,
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ],
      ),
    );
  }
}
