import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/model/tax_model.dart';
import '../../../../core/widgets/custom_card_h.dart';
import '../../../../core/widgets/textform_search_listing.dart';
import '../../../../model/expenseCategory.dart';
import '../../../../shared/widgets/forms/mobo_select_field.dart';
import '../../../../shared/widgets/forms/mobo_text_field.dart';

class AddingForm extends StatelessWidget {
  List<ExpenseCategory> catogoryList;

  List<TaxModel> taxes;
  TextEditingController title;
  TextEditingController amount;
  double taxAmount;
  TextEditingController date;
  ExpenseCategory? selectedExpenseCategory;
  List<TaxModel>? selectedTax;
  Function(ExpenseCategory? catogory) categorySelection;
  Function(List<TaxModel> tax) taxSelection;
  Function(String value) gettingTax;

  AddingForm({
    super.key,
    this.selectedTax,
    this.selectedExpenseCategory,
    required this.catogoryList,
    required this.taxes,
    required this.title,
    required this.amount,
    required this.taxSelection,
    required this.categorySelection,
    required this.taxAmount,
    required this.date,
    required this.gettingTax,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    ///form view
    return customCardWithHeading(
      'Expense Details',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MoboTextField(
            controller: title,
            label: "Expense Description",
            isRequired: true,
            hintText: "Enter Expense Title",
            validator: MoboValidators.required('Expense description'),
          ),
          SizedBox(height: 10),
          MoboTextField(
            controller: amount,
            label: "Expense Amount",
            isRequired: true,
            hintText: "Enter Amount",
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: MoboValidators.requiredNumber('Amount'),
            onChanged: (value) {
              if (selectedTax != null) {
                gettingTax(value);
              }
            },
          ),

          SizedBox(height: 20),
          Text(
            "Tax : \$${taxAmount.toStringAsFixed(2)}",
            style: TextStyle(
              fontSize: 14,
              fontStyle: FontStyle.italic,
              color: isDark ? Colors.white : Colors.grey[800],
            ),
          ),

          SizedBox(height: 20),
          Text(
            "Date",
            style: GoogleFonts.manrope(
              fontSize: 13,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          SizedBox(height: 10),

          textFormSearchListingWidget(
            isDark: isDark,
            error: false,
            controller: date,
            readOnly: true,
            context: context,
            date: true,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedCalendar03,
              size: 20,
              color: isDark ? Colors.white : Colors.grey[700],
            ),
            hintText: "Date",
            isLeading: false,
            isSearching: false,
          ),

          const SizedBox(height: 20),

          // Wrapped in a FormField so the surrounding Form.validate() still
          // gates submission on a category having been chosen.
          FormField<int>(
            initialValue: selectedExpenseCategory?.id,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (value) =>
                value == null ? 'Please select a category' : null,
            builder: (field) {
              return MoboSingleSelectField<int>(
                label: 'Expense Category',
                isRequired: true,
                hintText: 'Select Category',
                panelTitle: 'Select Category',
                searchable: catogoryList.length > 6,
                errorText: field.errorText,
                options: catogoryList
                    .map(
                      (category) => MoboSelectOption<int>(
                        value: category.id,
                        label: category.name,
                      ),
                    )
                    .toList(),
                selected: selectedExpenseCategory?.id,
                onChanged: (id) {
                  field.didChange(id);
                  // Cleared with the field's close icon: the parent has to
                  // drop its selection too, or the field keeps showing it.
                  if (id == null) {
                    categorySelection(null);
                    return;
                  }
                  final match = catogoryList.where((c) => c.id == id).toList();
                  if (match.isNotEmpty) categorySelection(match.first);
                },
              );
            },
          ),
          SizedBox(height: 10),

          /// The app's standard multi-select, in place of the capsule grid —
          /// same chips, search and panel as every other multi-value field.
          MoboMultiSelectField<int>(
            label: 'Tax',
            hintText: 'Select taxes',
            panelTitle: 'Select Taxes',
            searchable: taxes.length > 6,
            options: taxes
                .map(
                  (tax) => MoboSelectOption<int>(
                    value: tax.id,
                    label: tax.name ?? '',
                  ),
                )
                .toList(),
            selected: (selectedTax ?? const <TaxModel>[])
                .map((tax) => tax.id)
                .toList(),
            onChanged: (ids) {
              final chosen = taxes
                  .where((tax) => ids.contains(tax.id))
                  .toList();
              taxSelection(chosen);

              if (amount.text.isNotEmpty) {
                gettingTax(amount.text);
              }
            },
          ),
        ],
      ),
    );
  }
}
