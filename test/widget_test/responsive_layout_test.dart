import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/core/utils/responsive.dart';
import 'package:mobo_expenses/core/utils/show_back_dialog.dart';
import 'package:mobo_expenses/core/widgets/business_card.dart';
import 'package:mobo_expenses/features/home/category/widget/category_card.dart';
import 'package:mobo_expenses/features/settings/providers/settings_provider.dart';
import 'package:provider/provider.dart';

import 'mocks/mock_provider.dart';

/// The screen sizes and font scales the cards and dialogs have to survive:
/// a small phone, a common phone, and a tablet, each at the default font
/// scale and at the largest scale the app honours.
const _sizes = <String, Size>{
  'small phone': Size(320, 640),
  'phone': Size(411, 891),
  'tablet': Size(800, 1280),
};
const _scales = <double>[1.0, 1.3, 2.0];

Widget _host(Widget child) => MoboTextScaleClamp(child: Scaffold(body: child));

Future<void> _pump(
  WidgetTester tester,
  Size size,
  double scale,
  Widget child,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: ChangeNotifierProvider<SettingsProvider>.value(
        value: MockSettingsProvider(),
        child: MaterialApp(home: _host(child)),
      ),
    ),
  );
}

void main() {
  group('dashboard stat cards', () {
    for (final entry in _sizes.entries) {
      for (final scale in _scales) {
        testWidgets('fit on ${entry.key} at ${scale}x text', (tester) async {
          await _pump(
            tester,
            entry.value,
            scale,
            Builder(
              builder: (context) => Padding(
                padding: const EdgeInsets.all(20),
                child: GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: statCardGridDelegate(context),
                  children: [
                    businessCardWidget(
                      context: context,
                      title: 'Expense',
                      subtitle: 'Total Company Expense',
                      amount: '15076.00',
                      icon: const HugeIcon(
                        icon: HugeIcons.strokeRoundedOffice,
                        size: 20,
                      ),
                      bgColor: Colors.green.shade100,
                    ),
                    businessCardWidget(
                      context: context,
                      title: 'Rejected',
                      subtitle: 'Total No.Rejected By Company',
                      amount: '0',
                      icon: const HugeIcon(
                        icon: HugeIcons.strokeRoundedCancelCircle,
                        size: 20,
                      ),
                      bgColor: Colors.red.shade100,
                    ),
                    businessCardWidget(
                      context: context,
                      title: 'Waiting Reimbursement',
                      subtitle: 'Total No. pending Approvals',
                      amount: '1234567.89',
                      icon: const HugeIcon(
                        icon: HugeIcons.strokeRoundedLoading01,
                        size: 20,
                      ),
                      bgColor: Colors.blue.shade100,
                    ),
                  ],
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('category cards', () {
    for (final entry in _sizes.entries) {
      for (final scale in _scales) {
        testWidgets('fit on ${entry.key} at ${scale}x text', (tester) async {
          await _pump(
            tester,
            entry.value,
            scale,
            Builder(
              builder: (context) => GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: categoryGridDelegate(context),
                children: const [
                  CategoryCardWidget(
                    name: 'Communication',
                    defaultCode: 'COMM',
                    bytes: null,
                  ),
                  CategoryCardWidget(
                    name: 'A very long expense category name',
                    defaultCode: '',
                    bytes: null,
                  ),
                ],
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('confirm dialog', () {
    for (final entry in _sizes.entries) {
      for (final scale in _scales) {
        testWidgets('fits on ${entry.key} at ${scale}x text', (tester) async {
          late BuildContext ctx;
          await _pump(
            tester,
            entry.value,
            scale,
            Builder(
              builder: (context) {
                ctx = context;
                return const SizedBox.shrink();
              },
            ),
          );
          showBackDialog(
            ctx,
            title: 'Submit Expense?',
            subtitle: 'Are you sure you want to Submit Laptop?',
            leftButtonName: 'Cancel',
            rightButtonName: 'Submit',
            function: () {},
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // The confirm label stays on one line rather than wrapping.
          final label = tester.widget<Text>(
            find.descendant(
              of: find.byKey(const Key('Success')),
              matching: find.byType(Text),
            ),
          );
          expect(label.maxLines, 1);
        });
      }
    }
  });
}
