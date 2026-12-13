
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/model/partner_model.dart';

class PartnerReport {
  static Future<void> generateAndPrint({
    required List<PartnerModel> partners,
    required String currency,
    required bool isArabic,
  }) async {
    if (partners.isEmpty) return;

    // Sort partners for the report only.
    // Admin comes first, then secondary partners by capital share descending.
    final sortedPartners = List<PartnerModel>.from(partners);

    sortedPartners.sort((a, b) {
      if (a.isAdmin && !b.isAdmin) return -1;
      if (!a.isAdmin && b.isAdmin) return 1;

      return b.partnersPercentage.compareTo(a.partnersPercentage);
    });

    final regularFont = pw.Font.ttf(
      await rootBundle.load(
        'assets/fonts/NotoNaskhArabic-Regular.ttf',
      ),
    );

    final boldFont = pw.Font.ttf(
      await rootBundle.load(
        'assets/fonts/NotoNaskhArabic-Bold.ttf',
      ),
    );

    final pdf = pw.Document();

    final theme = pw.ThemeData.withFont(
      base: regularFont,
      bold: boldFont,
    );

    const primaryGreen = PdfColor(0.0, 0.36, 0.33);
    const lightGreen = PdfColor(0.91, 0.97, 0.94);
    const softBlue = PdfColor(0.94, 0.96, 1.0);
    const navyText = PdfColor(0.07, 0.11, 0.18);
    const secondaryText = PdfColor(0.40, 0.45, 0.48);
    const borderColor = PdfColor(0.82, 0.87, 0.91);
    const profitGreen = PdfColor(0.0, 0.42, 0.30);
    const lossRed = PdfColor(0.73, 0.10, 0.10);

    final locale = isArabic ? 'ar' : 'en';

    final dateFormat = DateFormat('dd/MM/yyyy', locale);
    final numberFormat = NumberFormat('#,##0.00', locale);

    final direction = isArabic
        ? pw.TextDirection.rtl
        : pw.TextDirection.ltr;

    final reportDate = dateFormat.format(DateTime.now());

    String text(String ar, String en) {
      return isArabic ? ar : en;
    }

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

    String formatMoney(double value) {
      return '${numberFormat.format(value)} $currency';
    }

    pw.Widget buildText(
        String value, {
          double fontSize = 9,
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
          textAlign: textAlign ??
              (textDirection == pw.TextDirection.rtl
                  ? pw.TextAlign.right
                  : pw.TextAlign.left),
          style: pw.TextStyle(
            fontSize: fontSize,
            color: color,
            fontWeight: isBold
                ? pw.FontWeight.bold
                : pw.FontWeight.normal,
          ),
        ),
      );
    }

    double totalMainCapital = 0;

    for (final partner in sortedPartners) {
      totalMainCapital += partner.mainCapital;
    }

    pw.Widget summaryItem({
      required String title,
      required String value,
    }) {
      return pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          decoration: pw.BoxDecoration(
            color: lightGreen,
            borderRadius: pw.BorderRadius.circular(5),
            border: pw.Border.all(
              color: borderColor,
              width: 0.5,
            ),
          ),
          child: pw.Column(
            children: [
              buildText(
                title,
                fontSize: 8,
                color: secondaryText,
                isBold: true,
                textAlign: pw.TextAlign.center,
              ),
              pw.SizedBox(height: 4),
              buildText(
                value,
                fontSize: 11,
                color: primaryGreen,
                isBold: true,
                textAlign: pw.TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    pw.Widget metricItem({
      required String title,
      required String value,
      PdfColor valueColor = navyText,
    }) {
      return pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(
            horizontal: 7,
            vertical: 6,
          ),
          decoration: pw.BoxDecoration(
            color: softBlue,
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              buildText(
                title,
                fontSize: 8,
                color: secondaryText,
                isBold: true,
                textAlign: pw.TextAlign.center,
              ),
              pw.SizedBox(height: 3),
              buildText(
                value,
                fontSize: 9,
                color: valueColor,
                isBold: true,
                textAlign: pw.TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    pw.Widget partnerCard(
        PartnerModel partner,
        int index,
        ) {
      final capitalDifference =
          partner.partnerNewCapital - partner.mainCapital;

      final partnerType = partner.isAdmin
          ? text('أدمن', 'Admin')
          : text('شريك ثانوي', 'Secondary Partner');

      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 9),
        padding: const pw.EdgeInsets.all(9),
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(
            color: borderColor,
            width: 0.7,
          ),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Directionality(
              textDirection: direction,
              child: pw.Row(
                children: [
                  pw.Container(
                    width: 23,
                    height: 23,
                    alignment: pw.Alignment.center,
                    decoration: pw.BoxDecoration(
                      color: lightGreen,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: buildText(
                      '${index + 1}',
                      fontSize: 9,
                      color: primaryGreen,
                      isBold: true,
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                  pw.SizedBox(width: 7),
                  pw.Expanded(
                    child: buildText(
                      partner.name.trim().isEmpty
                          ? text('بدون اسم', 'Unnamed Partner')
                          : partner.name,
                      fontSize: 11,
                      color: navyText,
                      isBold: true,
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: pw.BoxDecoration(
                      color: lightGreen,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: buildText(
                      partnerType,
                      fontSize: 8,
                      color: primaryGreen,
                      isBold: true,
                    ),
                  ),
                ],
              ),
            ),

            pw.SizedBox(height: 7),

            pw.Directionality(
              textDirection: direction,
              child: pw.Row(
                children: [
                  metricItem(
                    title: text(
                      'رأس المال الأساسي',
                      'Main Capital',
                    ),
                    value: formatMoney(partner.mainCapital),
                  ),
                  pw.SizedBox(width: 6),
                  metricItem(
                    title: text(
                      'رأس المال الجديد',
                      'New Capital',
                    ),
                    value: formatMoney(partner.partnerNewCapital),
                    valueColor: primaryGreen,
                  ),
                ],
              ),
            ),

            pw.SizedBox(height: 5),

            pw.Directionality(
              textDirection: direction,
              child: pw.Row(
                children: [
                  metricItem(
                    title: text('صافي الربح', 'Net Profit'),
                    value: formatMoney(partner.partnerNetProfit),
                    valueColor: partner.partnerNetProfit >= 0
                        ? profitGreen
                        : lossRed,
                  ),
                  pw.SizedBox(width: 6),
                  metricItem(
                    title: text(
                      'فرق رأس المال',
                      'Capital Difference',
                    ),
                    value: formatMoney(capitalDifference),
                    valueColor: capitalDifference >= 0
                        ? profitGreen
                        : lossRed,
                  ),
                ],
              ),
            ),

            pw.SizedBox(height: 5),

            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 5,
              ),
              decoration: pw.BoxDecoration(
                color: lightGreen,
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Directionality(
                textDirection: direction,
                child: pw.Row(
                  children: [
                    pw.Expanded(
                      child: buildText(
                        '${text('نسبة رأس المال', 'Capital Share')}: '
                            '${numberFormat.format(partner.partnersPercentage)}%',
                        fontSize: 8,
                        color: primaryGreen,
                        isBold: true,
                      ),
                    ),
                    pw.SizedBox(width: 8),
                    pw.Expanded(
                      child: buildText(
                        '${text('نسبة الأرباح', 'Profit Share')}: '
                            '${numberFormat.format(partner.profitMargin)}%',
                        fontSize: 8,
                        color: primaryGreen,
                        isBold: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: theme,
        textDirection: direction,
        margin: const pw.EdgeInsets.fromLTRB(
          28,
          25,
          28,
          48,
        ),
        footer: (context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(top: 7),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(
                  color: borderColor,
                  width: 0.5,
                ),
              ),
            ),
            child: pw.Stack(
              alignment: pw.Alignment.center,
              children: [
                pw.Center(
                  child: buildText(
                    '${text('تاريخ التقرير', 'Report Date')}: $reportDate',
                    fontSize: 8,
                    color: secondaryText,
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Align(
                  alignment: isArabic
                      ? pw.Alignment.centerLeft
                      : pw.Alignment.centerRight,
                  child: buildText(
                    '${context.pageNumber} / ${context.pagesCount}',
                    fontSize: 8,
                    color: secondaryText,
                  ),
                ),
              ],
            ),
          );
        },
        build: (context) {
          final widgets = <pw.Widget>[];

          widgets.add(
            pw.Center(
              child: buildText(
                text('تقرير الشركاء', 'Partners Report'),
                fontSize: 20,
                color: primaryGreen,
                isBold: true,
                textAlign: pw.TextAlign.center,
              ),
            ),
          );

          widgets.add(pw.SizedBox(height: 3));

          widgets.add(
            pw.Center(
              child: pw.Container(
                width: 55,
                height: 2,
                decoration: pw.BoxDecoration(
                  color: primaryGreen,
                  borderRadius: pw.BorderRadius.circular(3),
                ),
              ),
            ),
          );

          widgets.add(pw.SizedBox(height: 12));

          widgets.add(
            pw.Directionality(
              textDirection: direction,
              child: pw.Row(
                children: [
                  summaryItem(
                    title: text(
                      'إجمالي رأس المال الأساسي',
                      'Total Main Capital',
                    ),
                    value: formatMoney(totalMainCapital),
                  ),
                  summaryItem(
                    title: text('عدد الشركاء', 'Partners Count'),
                    value: sortedPartners.length.toString(),
                  ),
                ],
              ),
            ),
          );

          widgets.add(pw.SizedBox(height: 13));

          widgets.add(
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 6,
              ),
              margin: const pw.EdgeInsets.only(bottom: 8),
              decoration: pw.BoxDecoration(
                color: lightGreen,
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: buildText(
                text('بيانات الشركاء', 'Partners Details'),
                fontSize: 11,
                color: primaryGreen,
                isBold: true,
              ),
            ),
          );

          for (int index = 0; index < sortedPartners.length; index++) {
            widgets.add(
              partnerCard(sortedPartners[index], index),
            );
          }

          widgets.add(pw.SizedBox(height: 5));

          widgets.add(
            pw.Center(
              child: buildText(
                text(
                  'تم إنشاء هذا التقرير من تطبيق إدارة الأقساط الذكية',
                  'Generated by Smart Installment Management',
                ),
                fontSize: 8,
                color: secondaryText,
                textAlign: pw.TextAlign.center,
              ),
            ),
          );

          return widgets;
        },
      ),
    );

    final bytes = await pdf.save();

    await Printing.layoutPdf(
      name: 'partners_report.pdf',
      onLayout: (format) async => bytes,
    );
  }
}
