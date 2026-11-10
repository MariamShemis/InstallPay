import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:smart_installment_management/core/services/local_notification_service.dart';
import 'package:smart_installment_management/features/notifications/data/services/daily_installment_summary_service.dart';
import 'package:smart_installment_management/features/notifications/data/services/daily_notification_history_service.dart';
import 'package:smart_installment_management/firebase_options.dart';
import 'package:workmanager/workmanager.dart';

const String dailyNotificationTask = 'daily_installment_summary';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();

      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      await LocalNotificationService.initialize();

      if (task != dailyNotificationTask) {
        return true;
      }

      final groups = await DailyInstallmentSummaryService.calculateSummary();

      if (groups.isEmpty) {
        return true;
      }

      await DailyNotificationHistoryService.saveToday(groups);
      final languageCode =
          inputData?['languageCode']?.toString() ?? 'en';

      final isArabic = languageCode == 'ar';
      final message = _buildMessage(groups: groups, isArabic: isArabic);

      await LocalNotificationService.showDailySummary(
        title: isArabic ? 'تذكير الأقساط' : 'Installment Reminder',
        message: message,
      );

      return true;
    } catch (e) {
      debugPrint('Daily notification worker error: $e');
      return false;
    }
  });
}

String _buildMessage({
  required List<DailyGroupCount> groups,
  required bool isArabic,
}) {
  final buffer = StringBuffer();

  for (final group in groups) {
    final parts = <String>[];

    if (group.overdueCount > 0) {
      if (isArabic) {
        parts.add(
          '${group.overdueCount} ${_arabicCustomerWord(group.overdueCount)} متأخر',
        );
      } else {
        parts.add(
          '${group.overdueCount} ${group.overdueCount == 1 ? 'overdue customer' : 'overdue customers'}',
        );
      }
    }

    if (group.dueTodayCount > 0) {
      if (isArabic) {
        parts.add(
          '${group.dueTodayCount} ${_arabicCustomerWord(group.dueTodayCount)} مستحق اليوم',
        );
      } else {
        parts.add(
          '${group.dueTodayCount} ${group.dueTodayCount == 1 ? 'customer' : 'customers'} due today',
        );
      }
    }

    if (parts.isNotEmpty) {
      final groupName = isArabic && group.groupName == 'Other'
          ? 'أخرى'
          : group.groupName;

      buffer.writeln('$groupName: ${parts.join(' - ')}');
    }
  }

  return buffer.toString().trim();
}

String _arabicCustomerWord(int count) {
  return count == 1 ? 'عميل' : 'عملاء';
}
