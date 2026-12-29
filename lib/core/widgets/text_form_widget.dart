import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import '../../provider/auth_provider.dart';
import '../theme/app_theme.dart';

Widget textFormWidget({
  final Function? onclick,
  required String hintText,
  required TextEditingController controller,
  required Widget icon,
  required bool isItPassword,
  required BuildContext context,
  bool? obscureText,
}) {
  return Consumer<AuthProvider>(
    builder: (context, authProvider, child) {
      return Container(
        constraints: BoxConstraints(minWidth: 400, maxWidth: 600),

        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Padding(padding: const EdgeInsets.only(left: 12), child: icon),
            Expanded(
              child: TextFormField(
                cursorColor: AppTheme.primaryColor,
                style: GoogleFonts.manrope(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.black,
                ),

                controller: controller,

                obscureText: isItPassword ? obscureText! : false,
                onChanged: (value) {
                  authProvider.changeErrorEmail(false);
                },

                decoration: InputDecoration(
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide.none,
                  ),

                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  hintText: hintText,
                  hintStyle: GoogleFonts.manrope(
                    fontSize: 14,
                    fontStyle: FontStyle.italic,
                    color: Colors.grey[400],
                  ),
                ),
              ),
            ),
            isItPassword
                ? GestureDetector(
                    onTap: () {
                      onclick;
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Icon(Icons.remove_red_eye, color: Colors.grey),
                    ),
                  )
                : authProvider.emptyEmail
                ? Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedAlertCircle,
                      color: Colors.red,
                      size: 18,
                    ),
                  )
                : SizedBox(),
          ],
        ),
      );
    },
  );
}
