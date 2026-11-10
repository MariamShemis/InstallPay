import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class InstallmentScheduleList extends StatelessWidget {
  final CustomerModel customer;
  final int selectedIndex;
  final Color primaryColor;
  final bool isDark;
  final String currency;
  final ValueChanged<int> onItemSelected;

  final Future<void> Function(
    int index,
    double currentAmount,
    String currentDate,
  )
  onEditPayment;

  const InstallmentScheduleList({
    super.key,
    required this.customer,
    required this.selectedIndex,
    required this.primaryColor,
    required this.isDark,
    required this.currency,
    required this.onItemSelected,
    required this.onEditPayment,
  });

  String _formatDate(String value, String locale) {
    final parsedDate = PaymentStatusHelper.parseDate(value);

    if (parsedDate == null) return value;

    return DateFormat('dd MMM yyyy', locale).format(parsedDate);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();

    final items = <Widget>[];
    var itemIndex = 0;

    if (customer.downPayment > 0) {
      final currentIndex = itemIndex;

      items.add(
        _buildPaymentTile(
          title: l10n.downPayment,
          date: customer.contractDate.isNotEmpty
              ? _formatDate(customer.contractDate, locale)
              : l10n.notAvailable,
          paidAtDate: customer.downPaymentPaidAtDate.isNotEmpty
              ? _formatDate(customer.downPaymentPaidAtDate, locale)
              : null,
          amount: customer.downPaymentPaidAmount > 0
              ? customer.downPaymentPaidAmount
              : customer.downPayment,
          originalAmount: customer.downPayment,
          paidAmount: customer.downPaymentPaidAmount > 0
              ? customer.downPaymentPaidAmount
              : customer.downPayment,
          isPaid: customer.isDownPaymentPaid,
          isZeroAmount: false,
          isOverdue:
              !customer.isDownPaymentPaid &&
              PaymentStatusHelper.statusForDate(customer.contractDate) ==
                  PaymentStatusHelper.overdue,
          isDueToday:
              !customer.isDownPaymentPaid &&
              PaymentStatusHelper.statusForDate(customer.contractDate) ==
                  PaymentStatusHelper.due,
          isFuture: false,
          isSelected: selectedIndex == currentIndex,
          onTap: () => onItemSelected(currentIndex),
          l10n: l10n,
          isDownPayment: true,
          onEdit: customer.isDownPaymentPaid
              ? () => onEditPayment(
                  currentIndex,
                  customer.downPaymentPaidAmount > 0
                      ? customer.downPaymentPaidAmount
                      : customer.downPayment,
                  customer.downPaymentPaidAtDate,
                )
              : null,
          statusText: _downPaymentStatusText(l10n),
        ),
      );

      itemIndex++;
    }

    for (int i = 0; i < customer.schedule.length; i++) {
      final installment = customer.schedule[i];
      final currentIndex = itemIndex;

      final isZeroAmount =
          installment.amount <= 0.001 && installment.paidAmount <= 0.001;

      final isPaid =
          !isZeroAmount &&
          (installment.isPaid || installment.remainingAmount <= 0.001);

      final parsedDueDate = PaymentStatusHelper.parseDate(installment.dueDate);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final isFuture =
          !isPaid &&
          !isZeroAmount &&
          parsedDueDate != null &&
          parsedDueDate.isAfter(today);

      final status = PaymentStatusHelper.installmentStatus(installment);

      final isOverdue =
          !isPaid && !isZeroAmount && status == PaymentStatusHelper.overdue;

      final isDueToday =
          !isPaid && !isZeroAmount && status == PaymentStatusHelper.due;

      items.add(
        _buildPaymentTile(
          title: l10n.installmentNumber(installment.installmentNumber),
          date: _formatDate(installment.dueDate, locale),
          paidAtDate: installment.paidAtDate.isNotEmpty
              ? _formatDate(installment.paidAtDate, locale)
              : null,
          amount: installment.paidAmount > 0
              ? installment.paidAmount
              : installment.amount,
          originalAmount: installment.originalAmount,
          paidAmount: installment.paidAmount,
          isPaid: isPaid,
          isZeroAmount: isZeroAmount,
          isOverdue: isOverdue,
          isDueToday: isDueToday,
          isFuture: isFuture,
          isSelected: selectedIndex == currentIndex,
          onTap: () => onItemSelected(currentIndex),
          onEdit: isPaid && installment.paidAmount > 0
              ? () => onEditPayment(
                  currentIndex,
                  installment.paidAmount,
                  installment.paidAtDate,
                )
              : null,
          l10n: l10n,
          isDownPayment: false,
          statusText: _installmentStatusText(
            l10n,
            isZeroAmount: isZeroAmount,
            isPaid: isPaid,
            isOverdue: isOverdue,
            isDueToday: isDueToday,
          ),
        ),
      );

      itemIndex++;
    }

    return Column(
      children: items
          .map(
            (item) => Padding(
              padding: EdgeInsets.only(bottom: 10.h),
              child: item,
            ),
          )
          .toList(),
    );
  }

  String _downPaymentStatusText(AppLocalizations l10n) {
    if (customer.isDownPaymentPaid) return l10n.paid;

    final status = PaymentStatusHelper.statusForDate(customer.contractDate);

    if (status == PaymentStatusHelper.overdue) return l10n.overdue;
    if (status == PaymentStatusHelper.due) return l10n.dueNow;

    return l10n.unpaid;
  }

  String _installmentStatusText(
    AppLocalizations l10n, {
    required bool isZeroAmount,
    required bool isPaid,
    required bool isOverdue,
    required bool isDueToday,
  }) {
    if (isZeroAmount) return l10n.adjusted;
    if (isPaid) return l10n.paid;
    if (isOverdue) return l10n.overdue;
    if (isDueToday) return l10n.dueNow;

    return l10n.unpaid;
  }

  Widget _buildPaymentTile({
    required String title,
    required String date,
    required String? paidAtDate,
    required double amount,
    required double originalAmount,
    required double paidAmount,
    required bool isPaid,
    required bool isZeroAmount,
    required bool isOverdue,
    required bool isDueToday,
    required bool isFuture,
    required bool isSelected,
    required VoidCallback onTap,
    required VoidCallback? onEdit,
    required String statusText,
    required AppLocalizations l10n,
    required bool isDownPayment,
  }) {
    final statusColor = isZeroAmount
        ? _futureColor
        : isPaid
        ? (isDark ? ColorManager.darkAccentGreen1 : ColorManager.green)
        : isOverdue
        ? (isDark ? ColorManager.redErrorDark : ColorManager.red)
        : isDueToday
        ? ColorManager.warningOrange
        : _futureColor;

    final hasDifferentPaidAmount =
        isPaid && paidAmount > 0 && (paidAmount - originalAmount).abs() > 0.001;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.r),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: REdgeInsets.all(12),
        decoration: _cardDecoration(
          isSelected: isSelected,
          isPaid: isPaid,
          isFuture: isFuture,
          isZeroAmount: isZeroAmount,
          hasDifferentPaidAmount: hasDifferentPaidAmount,
          paidAmount: paidAmount,
          originalAmount: originalAmount,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 34.r,
              height: 34.r,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(9.r),
              ),
              child: Text(
                isDownPayment ? 'D' : title.replaceAll(RegExp(r'[^0-9]'), ''),
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    date,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5.sp, color: _secondaryColor),
                  ),
                  SizedBox(height: 3.h),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5.sp,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                  ),
                  if (isPaid &&
                      paidAtDate != null &&
                      paidAtDate.isNotEmpty) ...[
                    SizedBox(height: 3.h),
                    Text(
                      l10n.paidOn(paidAtDate),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: REdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6.r),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 8.5.sp,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                SizedBox(height: 5.h),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      isZeroAmount ? '0' : amount.toStringAsFixed(0),
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                    SizedBox(width: 3.w),
                    Text(
                      currency,
                      style: TextStyle(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
                if (onEdit != null) ...[
                  SizedBox(height: 2.h),
                  TextButton.icon(
                    onPressed: onEdit,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.symmetric(
                        horizontal: 6.w,
                        vertical: 2.h,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: isDark
                          ? ColorManager.darkAccentGreen
                          : ColorManager.primaryColor,
                    ),
                    icon: Icon(Icons.edit_rounded, size: 12.sp),
                    label: Text(
                      l10n.edit,
                      style: TextStyle(
                        fontSize: 10.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration({
    required bool isSelected,
    required bool isPaid,
    required bool isFuture,
    required bool isZeroAmount,
    required bool hasDifferentPaidAmount,
    required double paidAmount,
    required double originalAmount,
  }) {
    Color cardBg;

    if (isZeroAmount) {
      cardBg = isDark ? const Color(0xFF151C24) : const Color(0xFFE5E7EB);
    } else if (hasDifferentPaidAmount && paidAmount < originalAmount) {
      cardBg = isDark ? const Color(0xFF493D1C) : const Color(0xFFFFF4CC);
    } else if (hasDifferentPaidAmount && paidAmount > originalAmount) {
      cardBg = isDark ? const Color(0xFF665018) : const Color(0xFFFFE08A);
    } else if (isFuture && !isPaid) {
      cardBg = isDark ? const Color(0xFF151C24) : const Color(0xFFE5E7EB);
    } else {
      cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    }

    Color borderColor = _borderColor;
    double borderWidth = 1.w;

    final needsRedBorder = !isPaid && !isFuture && !isZeroAmount && !isSelected;

    if (needsRedBorder) {
      borderColor = isDark ? ColorManager.redErrorDark : ColorManager.red;
      borderWidth = 2.w;
    } else if (isSelected && !isPaid && !isZeroAmount) {
      borderColor = primaryColor;
      borderWidth = 2.w;
    }

    return BoxDecoration(
      color: cardBg,
      borderRadius: BorderRadius.circular(12.r),
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: isSelected && !isDark && !isFuture && !isZeroAmount
          ? [
              BoxShadow(
                color: primaryColor.withOpacity(0.12),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ]
          : [],
    );
  }

  Color get _futureColor {
    return isDark ? const Color(0xFF64748B) : const Color(0xFF6B7280);
  }

  Color get _secondaryColor {
    return isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
  }

  Color get _borderColor {
    return isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
  }
}
