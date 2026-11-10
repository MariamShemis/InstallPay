import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class DelinquentCustomersDialog {
  static void show(
    BuildContext context, {
    required List<CustomerModel> customers,
  }) {
    final overdueCustomers = <CustomerModel>[];

    for (final customer in customers) {
      final overdueInstallments = _getOverdueInstallmentsCount(customer);
      final isDownPaymentOverdue = _isDownPaymentOverdue(customer);

      if (overdueInstallments > 0 || isDownPaymentOverdue) {
        overdueCustomers.add(customer);
      }
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        final theme = Theme.of(dialogContext);
        final isDark = theme.brightness == Brightness.dark;

        return AlertDialog(
          backgroundColor: isDark
              ? ColorManager.darkSurface
              : ColorManager.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.r),
          ),
          titlePadding: REdgeInsets.fromLTRB(20, 20, 20, 10),
          contentPadding: REdgeInsets.fromLTRB(20, 8, 20, 16),
          title: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: theme.colorScheme.error,
                size: 24.r,
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  l10n.overdueCustomers,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: REdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: theme.colorScheme.error.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: Text(
                  '${overdueCustomers.length}',
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.sp,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: overdueCustomers.isEmpty
                ? _buildEmptyState(dialogContext)
                : ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          MediaQuery.of(dialogContext).size.height * 0.55,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: overdueCustomers.length,
                      separatorBuilder: (context, index) {
                        return SizedBox(height: 10.h);
                      },
                      itemBuilder: (context, index) {
                        return _buildCustomerCard(
                          context,
                          customer: overdueCustomers[index],
                        );
                      },
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.close),
            ),
          ],
        );
      },
    );
  }

  static int _getOverdueInstallmentsCount(CustomerModel customer) {
    int count = 0;

    for (final installment in customer.schedule) {
      final status = PaymentStatusHelper.installmentStatus(installment);

      if (status == PaymentStatusHelper.overdue &&
          installment.remainingAmount > 0.001) {
        count++;
      }
    }

    return count;
  }

  static bool _isDownPaymentOverdue(CustomerModel customer) {
    if (customer.downPayment <= 0.001 || customer.isDownPaymentPaid) {
      return false;
    }

    return PaymentStatusHelper.statusForDate(customer.contractDate) ==
        PaymentStatusHelper.overdue;
  }

  static Widget _buildCustomerCard(
    BuildContext context, {
    required CustomerModel customer,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final overdueInstallments = _getOverdueInstallmentsCount(customer);
    final downPaymentOverdue = _isDownPaymentOverdue(customer);

    final totalOverduePayments =
        overdueInstallments + (downPaymentOverdue ? 1 : 0);

    final subtitleParts = <String>[];

    if (downPaymentOverdue) {
      subtitleParts.add(l10n.downPayment);
    }

    if (overdueInstallments > 0) {
      subtitleParts.add(l10n.installmentsCount(overdueInstallments));
    }

    return Container(
      padding: REdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? ColorManager.darkSurfaceVariant
            : ColorManager.redLight.withOpacity(0.35),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: theme.colorScheme.error.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 42.r,
            height: 42.r,
            decoration: BoxDecoration(
              color: theme.colorScheme.error.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.person_outline_rounded,
              color: theme.colorScheme.error,
              size: 22.r,
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customer.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  customer.groupName.trim().isEmpty
                      ? l10n.otherGroup
                      : customer.groupName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? ColorManager.darkMutedText
                        : ColorManager.greySecondaryText,
                  ),
                ),
                SizedBox(height: 5.h),
                Text(
                  subtitleParts.join(' + '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontSize: 11.sp,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Column(
            children: [
              Text(
                '$totalOverduePayments',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                l10n.overdue,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontSize: 10.sp,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _buildEmptyState(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Padding(
      padding: REdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            size: 42.r,
            color: ColorManager.greenMedium,
          ),
          SizedBox(height: 10.h),
          Text(
            l10n.noOverdueCustomers,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
