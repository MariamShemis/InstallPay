import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/notifications/data/model/daily_notification_model.dart';
import 'package:smart_installment_management/features/notifications/presentation/widgets/notification_group_item.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class NotificationDayCard extends StatelessWidget {
  final DailyNotificationModel notification;

  const NotificationDayCard({super.key, required this.notification});

  @override
  Widget build(BuildContext context) {
    final localization = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final date = DateTime.tryParse(notification.dateKey);
    final locale = Localizations.localeOf(context).languageCode;

    final formattedDate = date == null
        ? notification.dateKey
        : DateFormat.yMMMMd(locale).format(date);

    return Container(
      margin: REdgeInsets.only(bottom: 18),
      padding: REdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? ColorManager.darkSurface : ColorManager.white,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: isDark
              ? ColorManager.darkSurfaceVariant
              : const Color(0xFFE6EAF2),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: REdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? ColorManager.darkAccentGreen.withOpacity(0.1)
                      : ColorManager.primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(
                  Icons.calendar_month_rounded,
                  color: isDark
                      ? ColorManager.darkAccentGreen
                      : ColorManager.primaryColor,
                  size: 22.sp,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Text(
                  formattedDate,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '${notification.groups.length} ${localization.groups}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.hintColor,
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          for (final group in notification.groups)
            NotificationGroupItem(group: group),
        ],
      ),
    );
  }
}
