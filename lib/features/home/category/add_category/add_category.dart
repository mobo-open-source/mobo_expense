import 'dart:convert';
import 'dart:typed_data';
import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/material.dart';
import '../../../../shared/widgets/forms/mobo_select_field.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobo_expenses/model/tax_model.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/constants.dart';
import '../../../../core/utils/show_back_dialog.dart';
import '../../../../core/widgets/custom_card_h.dart';
import '../../../../core/widgets/submit_button.dart';
import '../../../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../home_screen.dart';
import '../../../../shared/widgets/forms/mobo_text_field.dart';

class AddCategoryScreen extends StatefulWidget {
  const AddCategoryScreen({super.key});

  @override
  State<AddCategoryScreen> createState() => _AddCategoryScreenState();
}

class _AddCategoryScreenState extends State<AddCategoryScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _submitting = false;

  /// True only while the form's own lists (parent categories, taxes) load.
  /// The shared `provider.isLoading` also flips on when the category is
  /// submitted and the list is reloaded, which replaced the form with the
  /// loading skeleton for a moment before leaving the page.
  bool _initialLoading = true;

  final nameController = TextEditingController();
  final codeController = TextEditingController();
  final costController = TextEditingController();
  final saleController = TextEditingController();
  final descriptionController = TextEditingController();
  final categoryController = TextEditingController();
  final taxController = TextEditingController();
  final reInvoicingExpense = TextEditingController();
  List<TaxModel> selectedTax = [];

  List<TaxModel> selectedSaleTax = [];

  Uint8List? selectedImage;

  bool get isFormValid => nameController.text.trim().isNotEmpty;

  /// Whether leaving now would throw away something the user did. Everything
  /// here starts empty, so anything present is theirs.
  bool get _hasUnsavedInput =>
      nameController.text.trim().isNotEmpty ||
      codeController.text.trim().isNotEmpty ||
      costController.text.trim().isNotEmpty ||
      saleController.text.trim().isNotEmpty ||
      descriptionController.text.trim().isNotEmpty ||
      categoryController.text.isNotEmpty ||
      selectedTax.isNotEmpty ||
      selectedImage != null;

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
  void initState() {
    super.initState();

    // Every field, not only the name: the back gate below has to notice a
    // price or a note typed on its own.
    for (final controller in [
      nameController,
      codeController,
      costController,
      saleController,
      descriptionController,
    ]) {
      controller.addListener(() {
        if (mounted) setState(() {});
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => _initialLoad());
  }

  Future<void> _initialLoad() async {
    final provider = context.read<CommonProvider>();
    try {
      provider.changingLoading(true);
      await provider.gettingProductCategory();
      await provider.getFullTaxWithoutCompany();
    } finally {
      provider.changingLoading(false);
      if (mounted) setState(() => _initialLoading = false);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    codeController.dispose();
    costController.dispose();
    saleController.dispose();
    descriptionController.dispose();
    categoryController.dispose();
    taxController.dispose();
    reInvoicingExpense.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (image != null) {
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() => selectedImage = bytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<CommonProvider>();

    return PopScope(
      canPop: !_hasUnsavedInput,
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
            "Create Category",
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontWeight: FontWeight.w600,
              fontSize: 20,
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
          // No bottom padding: the bar below supplies the gap above the
          // button (12, as in the Events create form).
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: _initialLoading
              ? _buildLoading()
              : _buildForm(isDark, provider),
        ),

        // Pinned under the form rather than scrolled with it, so Create is
        // always on screen however long the form is. Held back with the form
        // while it is replaced by the loading skeleton.
        bottomNavigationBar: _initialLoading
            ? null
            : Container(
                color: isDark ? Colors.grey[900] : MoboColor.white,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: submitButton(
                      title: "Create Category",
                      color: isFormValid ? MoboColor.redColor : Colors.black,
                      onclick: isFormValid ? _submit : null,
                      active: isFormValid,
                      isLoading: _submitting,
                      loadingLabel: 'Creating category...',
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  ///  Loading UI
  Widget _buildLoading() {
    const radius = BorderRadius.all(Radius.circular(MoboRadius.card));
    const margin = EdgeInsets.only(bottom: 20);
    const gap = SizedBox(height: 15);

    // Label line + input box, as drawn by MoboTextField.
    Widget field({double height = 50}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ShimmerLine(width: 90, height: 13),
        const SizedBox(height: 6),
        ShimmerBox(height: height, borderRadius: BorderRadius.circular(12)),
      ],
    );

    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        ShimmerCard(
          padding: MoboPadding.pagePadding,
          margin: margin,
          borderRadius: radius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ShimmerLine(width: 170, height: 20),
              gap,
              field(),
              gap,
              field(),
              const SizedBox(height: 25),
              field(),
            ],
          ),
        ),
        ShimmerCard(
          padding: MoboPadding.pagePadding,
          margin: margin,
          borderRadius: radius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ShimmerLine(width: 80, height: 20),
              gap,
              field(),
              gap,
              field(),
              const SizedBox(height: 25),
              const ShimmerLine(width: 100, height: 14),
              const SizedBox(height: 10),
              ShimmerBox(height: 50, borderRadius: BorderRadius.circular(12)),
            ],
          ),
        ),
        ShimmerCard(
          padding: MoboPadding.pagePadding,
          margin: margin,
          borderRadius: radius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 10),
              const ShimmerLine(width: 150, height: 18),
              const SizedBox(height: 20),
              const ShimmerLine(width: 140, height: 14),
              const SizedBox(height: 5),
              ShimmerBox(height: 140, borderRadius: BorderRadius.circular(12)),
              const SizedBox(height: 10),
              field(height: 100),
            ],
          ),
        ),
      ],
    );
  }

  ///  Form UI
  Widget _buildForm(bool isDark, CommonProvider provider) {
    return SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            /// Category info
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
                  const SizedBox(height: 15),

                  MoboTextField(
                    controller: codeController,
                    label: "Internal code",
                    hintText: "Eg: CTG,PDR...",
                  ),
                  const SizedBox(height: 15),

                  const SizedBox(height: 10),

                  provider.productCategoryLoading
                      ? const _SelectFieldSkeleton()
                      : MoboSingleSelectField<int>(
                          label: 'Parent Category',
                          hintText: 'Select Parent Category',
                          panelTitle: 'Select Parent Category',
                          searchable: provider.productCategory.length > 6,
                          options: provider.productCategory
                              .map(
                                (cat) => MoboSelectOption<int>(
                                  value: cat['id'] as int,
                                  label: (cat['display_name'] ?? '').toString(),
                                ),
                              )
                              .toList(),
                          selected: int.tryParse(categoryController.text),
                          onChanged: (id) {
                            setState(() {
                              categoryController.text = id?.toString() ?? '';
                            });
                          },
                        ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            /// Pricing
            customCardWithHeading(
              "Pricing",
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MoboTextField(
                    controller: costController,
                    label: "Price",
                    hintText: "Cost Price",
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  const SizedBox(height: 15),

                  MoboTextField(
                    controller: saleController,
                    label: "Sale Price",
                    hintText: "Sale Price",
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  const SizedBox(height: 15),

                  const SizedBox(height: 10),

                  Text("Purchase Tax"),
                  SizedBox(height: 5),

                  const SizedBox(height: 5),
                  provider.gettingfulltaxloading
                      ? const ShimmerBox(
                          height: 50,
                          borderRadius: BorderRadius.all(Radius.circular(12)),
                        )
                      : MoboMultiSelectField<int>(
                          hintText: 'Select Tax',
                          panelTitle: 'Select Tax',
                          searchable:
                              provider.totalTaxWithoutCompany.length > 6,
                          options: provider.totalTaxWithoutCompany
                              .map(
                                (tax) => MoboSelectOption<int>(
                                  value: tax.id,
                                  label: tax.name ?? '',
                                ),
                              )
                              .toList(),
                          selected: selectedTax.map((t) => t.id).toList(),
                          onChanged: (ids) {
                            setState(() {
                              selectedTax = provider.totalTaxWithoutCompany
                                  .where((t) => ids.contains(t.id))
                                  .toList();
                              taxController.text = selectedTax
                                  .map((e) => e.name ?? '')
                                  .where((n) => n.isNotEmpty)
                                  .join(', ');
                            });
                          },
                        ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            /// Image
            customCardWithHeading(
              "Other Information",
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Category Image(optional)"),
                  SizedBox(height: 5),
                  GestureDetector(
                    onTap: _pickImage,
                    child: Container(
                      height: 140,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.grey[800] : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                        image: selectedImage != null
                            ? DecorationImage(
                                image: MemoryImage(selectedImage!),
                                fit: BoxFit.contain,
                              )
                            : null,
                      ),
                      child: selectedImage == null
                          ? const Center(child: Text("Tap to add image"))
                          : null,
                    ),
                  ),

                  SizedBox(height: 10),
                  MoboTextField(
                    controller: descriptionController,
                    label: "Guideline",
                    maxLines: 4,
                    hintText: "eg: Hotels:only week days..",
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Submit
  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) {
      CustomSnackbar.showWarning(context, "Please fill required fields");
      return;
    }

    final data = {
      'name': nameController.text,
      'default_code': codeController.text,
      'standard_price': double.tryParse(costController.text) ?? 0,
      'lst_price': double.tryParse(saleController.text) ?? 0,
      'description': descriptionController.text,
    };

    if (categoryController.text.isNotEmpty) {
      data['categ_id'] = int.parse(categoryController.text);
    }
    if (taxController.text.isNotEmpty) {
      data['supplier_taxes_id'] = selectedTax.map((id) => [4, id.id]).toList();
    }
    if (selectedImage != null) {
      data['image_1920'] = base64Encode(selectedImage!);
    }

    setState(() => _submitting = true);
    try {
      final result = await context.read<CommonProvider>().submitCategory(
        data: data,
        name: nameController.text.trim(),
      );

      if (result) {
        await context.read<CommonProvider>().getAllCategory(reset: true);
        CustomSnackbar.showSuccess(context, "Category created successfully");

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => HomeScreen()),
          (_) => false,
        );
      } else {
        CustomSnackbar.showError(context, "Failed to create category");
      }
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(context, "Failed to create category");
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  ///  Inputs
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
