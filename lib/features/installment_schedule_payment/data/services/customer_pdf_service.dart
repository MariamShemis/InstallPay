import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/auth/data/model/user_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';

class CustomerPdfService {
  static Future<void> generateAndPrint({
    required CustomerModel customer,
    required UserModel investor,
    required String currency,
    required bool isArabic,
  }) async {
    final regularFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'),
    );

    final boldFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf'),
    );

    final pdf = pw.Document();

    final theme = pw.ThemeData.withFont(base: regularFont, bold: boldFont);

    // Light PDF color palette
    const primaryGreen = PdfColor(0.0, 0.36, 0.33);
    const lightGreen = PdfColor(0.91, 0.97, 0.94);
    const softBlue = PdfColor(0.94, 0.96, 1.0);
    const navyText = PdfColor(0.07, 0.11, 0.18);
    const secondaryText = PdfColor(0.40, 0.45, 0.48);
    const borderColor = PdfColor(0.82, 0.87, 0.91);
    const white = PdfColors.white;
    const paidGreen = PdfColor(0.0, 0.42, 0.30);
    const unpaidBlue = PdfColor(0.14, 0.39, 0.75);
    const overdueRed = PdfColor(0.73, 0.10, 0.10);
    const warningOrange = PdfColor(0.68, 0.40, 0.05);

    final locale = isArabic ? 'ar' : 'en';

    final dateFormat = DateFormat('dd/MM/yyyy', locale);
    final numberFormat = NumberFormat('#,##0.00', locale);

    final direction = isArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;

    String text(String ar, String en) {
      return isArabic ? ar : en;
    }

    // Detect Arabic characters independently of the app language.
    bool containsArabic(String value) {
      return RegExp(
        r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]',
      ).hasMatch(value);
    }

    pw.TextDirection getTextDirection(String value) {
      return containsArabic(value)
          ? pw.TextDirection.rtl
          : pw.TextDirection.ltr;
    }

    String formatDate(String value) {
      final parsedDate = PaymentStatusHelper.parseDate(value);

      if (parsedDate == null) {
        return value.isEmpty ? text('غير متاح', 'Not available') : value;
      }

      return dateFormat.format(parsedDate);
    }

    String formatMoney(double value) {
      return '${numberFormat.format(value)} $currency';
    }

    String installmentStatus({
      required bool isPaid,
      required bool isOverdue,
      required bool isDueToday,
      required bool isAdjusted,
    }) {
      if (isAdjusted) return text('تم التعديل', 'Adjusted');
      if (isPaid) return text('مدفوع', 'Paid');
      if (isOverdue) return text('متأخر', 'Overdue');
      if (isDueToday) return text('مستحق اليوم', 'Due today');

      return text('غير مدفوع', 'Unpaid');
    }

    PdfColor getStatusColor(String status) {
      if (status == text('مدفوع', 'Paid')) {
        return paidGreen;
      }

      if (status == text('متأخر', 'Overdue')) {
        return overdueRed;
      }

      if (status == text('مستحق اليوم', 'Due today')) {
        return warningOrange;
      }

      if (status == text('تم التعديل', 'Adjusted')) {
        return secondaryText;
      }

      return unpaidBlue;
    }

    final rows = <List<String>>[];

    // Down payment row
    if (customer.downPayment > 0) {
      final isPaid = customer.isDownPaymentPaid;

      rows.add([
        text('المقدم', 'Down payment'),
        formatDate(
          customer.isDownPaymentPaid
              ? customer.downPaymentPaidAtDate
              : customer.contractDate,
        ),
        formatMoney(customer.downPayment),
        formatMoney(
          customer.isDownPaymentPaid ? customer.downPaymentPaidAmount : 0,
        ),
        isPaid ? text('مدفوع', 'Paid') : text('غير مدفوع', 'Unpaid'),
      ]);
    }

    // Installments rows
    for (final installment in customer.schedule) {
      final isZeroAmount =
          installment.amount <= 0.001 && installment.paidAmount <= 0.001;

      final isPaid =
          !isZeroAmount &&
          (installment.isPaid || installment.remainingAmount <= 0.001);

      final status = PaymentStatusHelper.installmentStatus(installment);

      final isOverdue = !isPaid && status == PaymentStatusHelper.overdue;

      final isDueToday = !isPaid && status == PaymentStatusHelper.due;

      rows.add([
        text(
          'القسط ${installment.installmentNumber}',
          'Installment ${installment.installmentNumber}',
        ),
        formatDate(
          installment.paidAmount > 0 && installment.paidAtDate.isNotEmpty
              ? installment.paidAtDate
              : installment.dueDate,
        ),
        formatMoney(installment.originalAmount),
        formatMoney(installment.paidAmount),
        installmentStatus(
          isPaid: isPaid,
          isOverdue: isOverdue,
          isDueToday: isDueToday,
          isAdjusted: isZeroAmount,
        ),
      ]);
    }

    final reportDate = dateFormat.format(DateTime.now());

    final totalContract = customer.sellingPrice;
    final totalPaid = customer.totalPaid;
    final remaining = customer.remainingValue;

    // Text widget that detects the language of each value.
    pw.Widget buildText(
      String value, {
      double fontSize = 10,
      PdfColor color = navyText,
      bool isBold = false,
      pw.TextAlign? textAlign,
    }) {
      final textDirection = getTextDirection(value);

      return pw.Directionality(
        textDirection: textDirection,
        child: pw.Text(
          value,
          textDirection: textDirection,
          textAlign:
              textAlign ??
              (textDirection == pw.TextDirection.rtl
                  ? pw.TextAlign.right
                  : pw.TextAlign.left),
          style: pw.TextStyle(
            fontSize: fontSize,
            color: color,
            fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );
    }

    pw.Widget infoRow(String title, String value) {
      final displayedValue = value.isEmpty
          ? text('غير متاح', 'Not available')
          : value;

      return pw.Directionality(
        textDirection: direction,
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: borderColor, width: 0.4),
            ),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                flex: 2,
                child: buildText(
                  title,
                  fontSize: 10,
                  color: primaryGreen,
                  isBold: true,
                ),
              ),
              pw.Expanded(
                flex: 3,
                child: buildText(displayedValue, fontSize: 10, color: navyText),
              ),
            ],
          ),
        ),
      );
    }

    pw.Widget sectionTitle(String title) {
      return pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        margin: const pw.EdgeInsets.only(top: 14, bottom: 8),
        decoration: pw.BoxDecoration(
          color: lightGreen,
          borderRadius: pw.BorderRadius.circular(5),
          border: pw.Border.all(
            color: const PdfColor(0.78, 0.89, 0.83),
            width: 0.6,
          ),
        ),
        child: buildText(
          title,
          fontSize: 12,
          color: primaryGreen,
          isBold: true,
        ),
      );
    }

    // Table cell with independent Arabic/English direction.
    pw.Widget tableCell(
      String value, {
      bool isHeader = false,
      PdfColor? color,
    }) {
      return pw.Container(
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.all(7),
        color: isHeader ? primaryGreen : null,
        child: buildText(
          value,
          fontSize: isHeader ? 8 : 8,
          color: isHeader ? white : (color ?? navyText),
          isBold: isHeader,
          textAlign: pw.TextAlign.center,
        ),
      );
    }

    final tableRows = <pw.TableRow>[
      pw.TableRow(
        children: [
          tableCell(text('القسط', 'Installment'), isHeader: true),
          tableCell(text('التاريخ', 'Date'), isHeader: true),
          tableCell(text('المبلغ المستحق', 'Scheduled Amount'), isHeader: true),
          tableCell(text('المدفوع فعليًا', 'Actual Paid'), isHeader: true),
          tableCell(text('الحالة', 'Status'), isHeader: true),
        ],
      ),
    ];

    for (final row in rows) {
      tableRows.add(
        pw.TableRow(
          children: [
            tableCell(row[0]),
            tableCell(row[1]),
            tableCell(row[2]),
            tableCell(row[3]),
            tableCell(row[4], color: getStatusColor(row[4])),
          ],
        ),
      );
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: theme,
        textDirection: direction,
        margin: const pw.EdgeInsets.all(32),
        build: (context) {
          return [
            pw.Directionality(
              textDirection: direction,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Center(
                    child: buildText(
                      text('تقرير عقد أقساط', 'Installment Contract Report'),
                      fontSize: 21,
                      color: primaryGreen,
                      isBold: true,
                      textAlign: pw.TextAlign.center,
                    ),
                  ),

                  pw.SizedBox(height: 5),

                  pw.Container(
                    width: 65,
                    height: 3,
                    alignment: pw.Alignment.center,
                    decoration: pw.BoxDecoration(
                      color: primaryGreen,
                      borderRadius: pw.BorderRadius.circular(5),
                    ),
                  ),

                  pw.SizedBox(height: 8),

                  pw.Center(
                    child: buildText(
                      '${text('تاريخ التقرير', 'Report date')}: $reportDate',
                      fontSize: 10,
                      color: secondaryText,
                      textAlign: pw.TextAlign.center,
                    ),
                  ),

                  sectionTitle(text('بيانات صاحب الحساب', 'Account Owner')),

                  infoRow(text('اسم المستثمر', 'Investor name'), investor.name),

                  infoRow(
                    text('رقم الهاتف', 'Phone number'),
                    investor.phoneNumber,
                  ),

                  sectionTitle(text('بيانات العقد', 'Contract Details')),

                  pw.Container(
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      color: softBlue,
                      borderRadius: pw.BorderRadius.circular(6),
                      border: pw.Border.all(color: borderColor, width: 0.6),
                    ),
                    child: pw.Column(
                      children: [
                        infoRow(
                          text('اسم المجموعة', 'Group name'),
                          customer.groupName,
                        ),
                        infoRow(
                          text('اسم العميل', 'Customer name'),
                          customer.customerName,
                        ),
                        infoRow(
                          text('اسم العقد', 'Contract name'),
                          customer.contractName,
                        ),
                      ],
                    ),
                  ),

                  sectionTitle(text('ملخص الحساب', 'Financial Summary')),

                  infoRow(
                    text('إجمالي قيمة العقد', 'Total contract amount'),
                    formatMoney(totalContract),
                  ),

                  infoRow(
                    text('المقدم', 'Down payment'),
                    formatMoney(customer.downPayment),
                  ),

                  infoRow(
                    text('الدين بعد خصم المقدم', 'Debt after down payment'),
                    formatMoney(customer.debtAmount),
                  ),

                  infoRow(
                    text('إجمالي المدفوع', 'Total paid'),
                    formatMoney(totalPaid),
                  ),

                  infoRow(
                    text('المبلغ المتبقي', 'Remaining amount'),
                    formatMoney(remaining),
                  ),

                  sectionTitle(text('جدول الأقساط', 'Installment Schedule')),

                  pw.Table(
                    border: pw.TableBorder.all(color: borderColor, width: 0.5),
                    defaultVerticalAlignment:
                        pw.TableCellVerticalAlignment.middle,
                    columnWidths: {
                      0: const pw.FlexColumnWidth(1.3),
                      1: const pw.FlexColumnWidth(1.2),
                      2: const pw.FlexColumnWidth(1.5),
                      3: const pw.FlexColumnWidth(1.5),
                      4: const pw.FlexColumnWidth(1.0),
                    },
                    children: tableRows,
                  ),

                  pw.SizedBox(height: 35),

                  pw.Directionality(
                    textDirection: direction,
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Column(
                            children: [
                              buildText(
                                text('توقيع العميل', 'Customer Signature'),
                                color: primaryGreen,
                                isBold: true,
                                textAlign: pw.TextAlign.center,
                              ),
                              pw.SizedBox(height: 35),
                              pw.Container(
                                width: 130,
                                decoration: const pw.BoxDecoration(
                                  border: pw.Border(
                                    bottom: pw.BorderSide(
                                      color: primaryGreen,
                                      width: 1,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        pw.SizedBox(width: 25),

                        pw.Expanded(
                          child: pw.Column(
                            children: [
                              buildText(
                                text('توقيع الدائن', 'Creditor Signature'),
                                color: primaryGreen,
                                isBold: true,
                                textAlign: pw.TextAlign.center,
                              ),
                              pw.SizedBox(height: 35),
                              pw.Container(
                                width: 130,
                                decoration: const pw.BoxDecoration(
                                  border: pw.Border(
                                    bottom: pw.BorderSide(
                                      color: primaryGreen,
                                      width: 1,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ];
        },
      ),
    );

    final bytes = await pdf.save();

    await Printing.layoutPdf(
      name: 'report.pdf',
      onLayout: (format) async => bytes,
    );
  }
}
