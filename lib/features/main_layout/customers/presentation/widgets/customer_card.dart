import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class CustomerCard extends StatelessWidget {
  final CustomerModel customer;
  final String currency;
  final VoidCallback? onViewDetails;
  final VoidCallback? onPayInstallment;
  final VoidCallback? onArchive;
  final VoidCallback? onRestore;
  final bool isArchivedView;

  const CustomerCard({
    super.key,
    required this.customer,
    required this.currency,
    this.onViewDetails,
    this.onPayInstallment,
    this.onArchive,
    this.onRestore,
    this.isArchivedView = false,
  });

  String get _initials {
    final names = customer.customerName.trim().split(' ');

    if (names.isEmpty || names.first.isEmpty) return 'C';

    if (names.length == 1) {
      return names.first[0].toUpperCase();
    }

    return '${names.first[0]}${names.last[0]}'.toUpperCase();
  }

  String _statusLabel(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    switch (customer.status.trim().toLowerCase()) {
      case 'paid':
        return l10n.paid;
      case 'due':
        return l10n.due;
      case 'overdue':
        return l10n.overdue;
      case 'unpaid':
      default:
        return l10n.unpaid;
    }
  }

  Color _statusTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    switch (customer.status.trim().toLowerCase()) {
      case 'paid':
        return isDark ? ColorManager.darkAccentGreen1 : ColorManager.green;
      case 'overdue':
        return isDark ? ColorManager.redErrorDark : ColorManager.red;
      case 'due':
        return ColorManager.warningOrange;
      case 'unpaid':
        return isDark
            ? ColorManager.unPaidDarkColor
            : ColorManager.unPaidLightColor;
      default:
        return ColorManager.greenAccent;
    }
  }

  String get _phoneNumber1 {
    return customer.phoneNumber1.trim().isNotEmpty
        ? customer.phoneNumber1.trim()
        : customer.customerPhone.trim();
  }

  String get _phoneNumber2 => customer.phoneNumber2.trim();

  bool get _hasUnpaidDownPayment {
    return customer.downPayment > 0 && !customer.isDownPaymentPaid;
  }

  String get _displayDueDate {
    if (_hasUnpaidDownPayment) {
      return customer.downPaymentPaidAtDate.isNotEmpty
          ? customer.downPaymentPaidAtDate
          : customer.contractDate;
    }

    return customer.nextDueDate;
  }

  double get _displayDueAmount {
    if (_hasUnpaidDownPayment) {
      return customer.downPayment;
    }

    return customer.installmentAmount;
  }


  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    final cardBg = isDark ? ColorManager.darkSurface : ColorManager.white;

    final borderColor = isDark
        ? ColorManager.darkSurfaceVariant
        : ColorManager.blueLightTint;

    final innerCardBg = isDark
        ? ColorManager.darkSurfaceVariant
        : ColorManager.blueSoftBackground;

    final primaryTextColor = isDark
        ? ColorManager.white
        : ColorManager.navyText;

    final secondaryTextColor = isDark
        ? ColorManager.darkMutedText
        : ColorManager.greyDark;

    final avatarBg = isDark ? ColorManager.navyDark : ColorManager.greyLight;

    final avatarTextColor = isDark
        ? ColorManager.darkAccentGreen1
        : ColorManager.green;

    final accentGreenBg = isDark
        ? ColorManager.darkGreenOpacity30
        : ColorManager.greenOpacity10;

    final accentGreenText = isDark
        ? ColorManager.darkAccentGreen1
        : ColorManager.green;

    final progressColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.green;

    final primaryBtnColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;

    final secondaryBtnBg = isDark
        ? ColorManager.darkCardBg
        : ColorManager.greyLight;

    final progress = customer.paymentProgress;

    final archiveText = isArabic ? 'أرشفة' : 'Archive';
    final restoreText = isArabic ? 'استعادة' : 'Restore';

    final isCompleted = customer.isCompleted;

    final imageProvider = LocalImageService.getRecordImageProvider(
      customer.toMap(),
      remoteKey: 'imageUrl',
    );

    return GestureDetector(
      onTap: onViewDetails,
      child: Container(
        padding: REdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(color: borderColor, width: 1.w),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? ColorManager.black.withOpacity(0.35)
                  : ColorManager.navyText.withOpacity(0.06),
              blurRadius: 16.r,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20.r,
                  backgroundColor: avatarBg,
                  backgroundImage: imageProvider,
                  child: imageProvider == null
                      ? Text(
                    _initials,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                      color: avatarTextColor,
                    ),
                  )
                      : null,
                ),
                SizedBox(width: 10.w),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customer.customerName,
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.bold,
                          color: primaryTextColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 2.h),
                      if (_phoneNumber1.isNotEmpty)
                        Text(
                          _phoneNumber1,
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: secondaryTextColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (_phoneNumber2.isNotEmpty)
                        Text(
                          _phoneNumber2,
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: secondaryTextColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                SizedBox(width: 6.w),
                Expanded(
                  flex: 5,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Container(
                          padding: REdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _statusTextColor(context).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20.r),
                            border: Border.all(
                              color: _statusTextColor(
                                context,
                              ).withOpacity(0.35),
                            ),
                          ),
                          child: Text(
                            _statusLabel(context),
                            style: TextStyle(
                              color: _statusTextColor(context),
                              fontSize: 10.sp,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Flexible(
                        child: Container(
                          padding: REdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: innerCardBg,
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Text(
                            customer.groupName,
                            style: TextStyle(
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w600,
                              color: primaryTextColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),

            Container(
              padding: REdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: innerCardBg,
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      _hasUnpaidDownPayment
                          ? (isArabic ? 'تاريخ المقدم' : 'Down Payment Date')
                          : l10n.nextDueDate,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: secondaryTextColor,
                      ),
                    ),
                  ),
                  SizedBox(width: 6.w),
                  Flexible(
                    flex: 3,
                    child: Text(
                      '${_displayDueAmount.toStringAsFixed(0)} $currency',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5.sp,
                        color: accentGreenText,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  SizedBox(width: 6.w),
                  Expanded(
                    flex: 3,
                    child: Text(
                      _displayDueDate.isEmpty ? '-' : _displayDueDate,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? ColorManager.redErrorDark
                            : ColorManager.red,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Container(
            //   padding: REdgeInsets.symmetric(horizontal: 12, vertical: 8),
            //   decoration: BoxDecoration(
            //     color: innerCardBg,
            //     borderRadius: BorderRadius.circular(10.r),
            //   ),
            //   child: Row(
            //     mainAxisAlignment: MainAxisAlignment.spaceBetween,
            //     children: [
            //       Text(
            //         '${l10n.nextDueDate} :',
            //         style: TextStyle(
            //           fontSize: 11.sp,
            //           color: secondaryTextColor,
            //         ),
            //       ),
            //       Text(
            //         customer.installmentAmount.toString(),
            //         style: TextStyle(
            //           fontSize: 12.sp,
            //           color: accentGreenText,
            //           fontWeight: FontWeight.bold
            //         ),
            //       ),
            //       Text(
            //         customer.nextDueDate.isEmpty
            //             ? '-'
            //             : customer.nextDueDate,
            //         style: TextStyle(
            //           fontSize: 12.sp,
            //           fontWeight: FontWeight.bold,
            //           color: isDark
            //               ? ColorManager.redErrorDark
            //               : ColorManager.red,
            //         ),
            //       ),
            //     ],
            //   ),
            // ),
            SizedBox(height: 12.h),
            Row(
              children: [
                _buildStatBox(
                  label: l10n.totalValue,
                  value:
                  '${customer.sellingPrice.toStringAsFixed(0)} $currency',
                  bg: innerCardBg,
                  textColor: primaryTextColor,
                ),
                SizedBox(width: 8.w),
                _buildStatBox(
                  label: l10n.collected,
                  value: '${customer.totalPaid.toStringAsFixed(0)} $currency',
                  bg: accentGreenBg,
                  textColor: accentGreenText,
                ),
                SizedBox(width: 8.w),
                _buildStatBox(
                  label: l10n.debt,
                  value:
                  '${customer.remainingValue.toStringAsFixed(0)} $currency',
                  bg: innerCardBg,
                  textColor: primaryTextColor,
                ),
              ],
            ),
            SizedBox(height: 14.h),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.paymentProgress,
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: secondaryTextColor,
                  ),
                ),
                Text(
                  '${(progress * 100).toStringAsFixed(1)}%',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    color: primaryTextColor,
                  ),
                ),
              ],
            ),
            SizedBox(height: 6.h),
            ClipRRect(
              borderRadius: BorderRadius.circular(4.r),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 8.h,
                backgroundColor: isDark
                    ? ColorManager.darkSurfaceVariant
                    : ColorManager.blueLightTint,
                valueColor: AlwaysStoppedAnimation<Color>(progressColor),
              ),
            ),
            SizedBox(height: 16.h),
            if (isArchivedView) ...[
              if (isCompleted)
                Container(
                  width: double.infinity,
                  height: 42.h,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accentGreenBg,
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: accentGreenText.withOpacity(0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 18.r,
                        color: accentGreenText,
                      ),
                      SizedBox(width: 7.w),
                      Text(
                        isArabic ? 'تم سداد كامل المبلغ' : 'Fully Paid',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                          color: accentGreenText,
                        ),
                      ),
                    ],
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  height: 42.h,
                  child: OutlinedButton.icon(
                    onPressed: onRestore,
                    icon: Icon(
                      Icons.unarchive_outlined,
                      size: 17.r,
                      color: primaryBtnColor,
                    ),
                    label: Text(
                      restoreText,
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.bold,
                        color: primaryBtnColor,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: primaryBtnColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                    ),
                  ),
                ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 42.h,
                      child: ElevatedButton.icon(
                        onPressed: onPayInstallment,
                        icon: Icon(
                          Icons.payments_outlined,
                          size: 16.r,
                          color: ColorManager.white,
                        ),
                        label: Text(
                          l10n.payInstallment,
                          style: TextStyle(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.bold,
                            color: ColorManager.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryBtnColor,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: SizedBox(
                      height: 42.h,
                      child: OutlinedButton.icon(
                        onPressed: onArchive,
                        icon: Icon(
                          Icons.archive_outlined,
                          size: 16.r,
                          color: isDark
                              ? ColorManager.darkMutedText
                              : ColorManager.greyDark,
                        ),
                        label: Text(
                          archiveText,
                          style: TextStyle(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? ColorManager.darkMutedText
                                : ColorManager.greyDark,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: secondaryBtnBg,
                          side: BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatBox({
    required String label,
    required String value,
    required Color bg,
    required Color textColor,
  }) {
    return Expanded(
      child: Container(
        padding: REdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10.sp,
                color: textColor.withOpacity(0.75),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: 4.h),
            Text(
              value,
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}