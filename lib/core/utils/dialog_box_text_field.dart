import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../constants/constants.dart';
import '../widgets/dialog_box.dart';
import 'responsive.dart';

dialogBoxWithTextField(
  BuildContext context,
  GlobalKey<FormState> formKey,
  TextEditingController controller,
  FutureOr<void> Function() function, {
  String? loadingLabel,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return Dialog(
        key: Key("refuse_dailog"),
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.isCompactWidth ? 16 : 24,
          vertical: 24,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: ConstrainedBox(
          // Bounds the dialog's width so the button Row's Expanded children
          // get a consistent width during both the intrinsic-size pass and
          // the actual layout pass — without this, an unconstrained Dialog
          // lets the two passes disagree and the Row overflows.
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(context.isCompactWidth ? 18 : 25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    height: 60,
                    width: 60,

                    decoration: BoxDecoration(
                      color: MoboColor.redColor.withAlpha(isDark ? 60 : 30),
                      shape: BoxShape.circle,
                    ),
                    padding: EdgeInsets.all(12),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedAlert02,
                      color: isDark ? Colors.white : MoboColor.redColor,
                    ),
                  ),
                  SizedBox(height: 10),

                  Text(
                    "Refuse Expense",
                    style: MoboText.h3.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  const SizedBox(height: 10),

                  Form(
                    key: formKey,
                    child: TextFormField(
                      controller: controller,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      style: MoboText.body.copyWith(
                        color: isDark ? Colors.white : Colors.black,
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter some thing ';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: isDark ? Colors.white10 : MoboColor.white,

                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        hintText: "Enter the reason",
                        hintStyle: MoboText.body.copyWith(
                          color: isDark ? Colors.white54 : Colors.grey,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  dialogActionButtons(
                    context,
                    cancelLabel: "cancel",
                    onCancel: () {
                      Navigator.pop(context, false);
                    },
                    confirmKey: Key("refuse_btn"),
                    confirmLabel: "Refuse",
                    loadingLabel: loadingLabel,
                    onConfirm: function,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
