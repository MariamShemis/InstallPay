import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/notifications/data/model/daily_notification_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class NotificationGroupItem extends StatelessWidget {
  final DailyNotificationGroup group;

  const NotificationGroupItem({super.key, required this.group});

  @override
  Widget build(BuildContext context) {
    final localization = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final groupName = group.groupName == 'Other'
        ? localization.other
        : group.groupName;

    return Padding(
      padding: REdgeInsets.only(bottom: 12),
      child: Container(
        width: double.infinity,
        padding: REdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark
              ? ColorManager.darkSurfaceVariant
              : const Color(0xFFF5F7FC),
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.folder_outlined,
                  color: isDark
                      ? ColorManager.darkAccentGreen
                      : ColorManager.primaryColor,
                  size: 20.sp,
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    groupName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            if (group.overdueCount > 0) ...[
              SizedBox(height: 12.h),
              _buildCountRow(
                context: context,
                icon: Icons.warning_amber_rounded,
                color: Colors.red,
                label: localization.overdueCustomers,
                count: group.overdueCount,
                isDark: isDark,
              ),
            ],
            if (group.dueTodayCount > 0) ...[
              SizedBox(height: 9.h),
              _buildCountRow(
                context: context,
                icon: Icons.today_outlined,
                color: Colors.orange,
                label: localization.customersDueToday,
                count: group.dueTodayCount,
                isDark: isDark,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCountRow({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String label,
    required int count,
    required bool isDark,
  }) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Icon(icon, color: color, size: 18.sp),
        SizedBox(width: 8.w),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? ColorManager.white : ColorManager.greyDark,
            ),
          ),
        ),
        Text(
          count.toString(),
          style: theme.textTheme.titleSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
