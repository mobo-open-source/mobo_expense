import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_expenses/provider/expense_provider.dart';
import 'package:mobo_expenses/services/currency_symbol.dart';
import 'package:mobo_expenses/services/payment_reciept.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/constants.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/submit_button.dart';
import 'package:mobo_expenses/core/services/document_saver.dart';
import 'package:mobo_expenses/shared/widgets/snackbars/document_save_feedback.dart';

class PaymentSlipPage extends StatefulWidget {
  final int id;

  const PaymentSlipPage({super.key, required this.id});

  @override
  State<PaymentSlipPage> createState() => _PaymentSlipPageState();
}

class _PaymentSlipPageState extends State<PaymentSlipPage> {
  /// True while the PDF is being generated and saved; drives the Download
  /// button's own loading state instead of a blocking dialog.
  bool _downloading = false;

  initialLoading() async {
    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );

    expenseProvider.gettingInvoice(widget.id, context);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => initialLoading());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final width = MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,
        title: Text(
          "Payment Slip",
          style: MoboText.h2.copyWith(
            color: isDark ? Colors.white : Colors.black,
          ),
        ),

        leading: GestureDetector(
          onTap: () {
            Navigator.pop(context);
          },
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
        ),
      ),
      body: Consumer<ExpenseProvider>(
        builder: (context, expenseProvider, child) {
          final payslip = expenseProvider.paySlip;

          if (expenseProvider.invoiceLoading ||
              !expenseProvider.hasLoadedPaySlip) {
            return const _PaymentSlipSkeleton();
          }

          if (payslip == null || payslip.isEmpty) {
            return const Center(child: Text("No payment data found"));
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MoboRadius.card),
                    color: isDark ? Colors.grey[800] : Colors.white,
                    boxShadow: [MoboShadows.soft],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _odooText(payslip['name']),
                                    style: TextStyle(
                                      fontSize: 24,
                                      color: MoboColor.redColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                StatusBadge(
                                  label: _stateLabel(
                                    payslip['state'],
                                  ).toLowerCase(),
                                  color: statusColorFor(
                                    payslip['state'] is String
                                        ? payslip['state'] as String
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        _spaceBetween(
                          "Memo",
                          _odooText(payslip['memo']),
                          isDark,
                        ),

                        const SizedBox(height: 10),
                        _spaceBetween(
                          "Bill Date",
                          _odooText(payslip['date']),
                          isDark,
                        ),

                        const SizedBox(height: 10),
                        _spaceBetween(
                          "Journal",
                          payslip['journal_id'] is List
                              ? _odooText(payslip['journal_id'][1])
                              : "-",
                          isDark,
                        ),

                        SizedBox(height: 20),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Total Amount",
                              style: MoboText.h3.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : Colors.black,
                              ),
                            ),
                            CompanyCurrency(
                              fallback: _odooText(
                                payslip['currency_symbol'],
                                _odooText(
                                  payslip['currency_id'] is List
                                      ? payslip['currency_id'][1]
                                      : null,
                                  '',
                                ),
                              ),
                              builder: (context, symbol) => Text(
                                "$symbol ${_odooNum(payslip['amount']).toStringAsFixed(2)}",
                                style: MoboText.h3.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: MoboColor.redColor,
                                ),
                              ),
                            ),
                          ],
                        ),

                        SizedBox(height: 20),
                        submitButton(
                          leading: HugeIcon(
                            icon: HugeIcons.strokeRoundedFileDownload,
                            color: Colors.white,
                          ),
                          title: "Download",
                          loadingLabel: "Generating PDF...",
                          isLoading: _downloading,
                          color: MoboColor.redColor,
                          onclick: () async {
                            if (_downloading) return;
                            setState(() => _downloading = true);

                            try {
                              final services = OdooPdfDownloader();

                              final session =
                                  await OdooSessionManager.getCurrentSession();
                              final pdf = await services.downloadPaymentPdf(
                                odooUrl: session!.serverUrl,
                                sessionId: session.sessionId,
                                paymentId: payslip['id'],
                              );

                              final result = await DocumentSaver.save(
                                bytes: pdf,
                                fileName: 'Receipt_${payslip['id']}.pdf',
                                mimeType: 'application/pdf',
                              );
                              showDocumentSaveResult(
                                result,
                                fileType: '.pdf',
                                documentName: 'receipt',
                              );
                            } catch (e) {
                              showDocumentSaveFailure('receipt', e);
                            } finally {
                              if (mounted) setState(() => _downloading = false);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _spaceBetween(String title, String content, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ),
        Flexible(
          child: Text(
            content,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
          ),
        ),
      ],
    );
  }

  Widget _responsiveRow(
    String title,
    String value, {
    bool isBold = false,
    bool isMultiline = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: isMultiline
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              softWrap: true,
              overflow: TextOverflow.visible,
              style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
                color: valueColor ?? Colors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Odoo sends `false` for an unset field rather than null, so `?? "-"` lets a
/// bool through to a widget that wants a String. Anything that is not a
/// non-empty string (or a number) reads as [fallback] instead of crashing.
String _odooText(dynamic value, [String fallback = "-"]) {
  if (value is String) return value.isEmpty ? fallback : value;
  if (value is num) return value.toString();
  return fallback;
}

/// `account.payment`'s states as Odoo's own selection labels, across the
/// versions this app supports (19 added `in_process`, `paid`, `rejected`).
const _paymentStateLabels = {
  'draft': 'Draft',
  'in_process': 'In Process',
  'paid': 'Paid',
  'posted': 'Posted',
  'sent': 'Sent',
  'reconciled': 'Reconciled',
  'rejected': 'Rejected',
  'canceled': 'Cancelled',
  'cancel': 'Cancelled',
};

/// A state key a person can read: `in_process` is a database value, not a
/// label. A state this app has no label for is still spaced and capitalised
/// rather than shown raw.
String _stateLabel(dynamic value) {
  if (value is! String || value.isEmpty) return "-";
  final known = _paymentStateLabels[value];
  if (known != null) return known;

  return value
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');
}

/// The numeric counterpart of [_odooText] — an unset amount comes back as
/// `false`, which an `as num?` cast throws on.
double _odooNum(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

/// Mirrors the loaded payment card: name + state chip, three label/value rows,
/// the total row and the full-width Download button.
class _PaymentSlipSkeleton extends StatelessWidget {
  const _PaymentSlipSkeleton();

  Widget _row(double valueWidth) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      const ShimmerLine(width: 70, height: 14),
      ShimmerLine(width: valueWidth, height: 14),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: ShimmerCard(
        padding: const EdgeInsets.all(20),
        borderRadius: BorderRadius.circular(MoboRadius.card),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const ShimmerLine(width: 160, height: 24),
                ShimmerBox(
                  height: 28,
                  width: 70,
                  borderRadius: BorderRadius.circular(20),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _row(140),
            const SizedBox(height: 10),
            _row(90),
            const SizedBox(height: 10),
            _row(110),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                ShimmerLine(width: 120, height: 20),
                ShimmerLine(width: 90, height: 20),
              ],
            ),
            const SizedBox(height: 20),
            ShimmerBox(
              height: 52,
              borderRadius: BorderRadius.circular(MoboRadius.button),
            ),
          ],
        ),
      ),
    );
  }
}
