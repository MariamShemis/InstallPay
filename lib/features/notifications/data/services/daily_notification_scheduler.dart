import 'package:flutter/foundation.dart';
import 'package:smart_installment_management/features/notifications/data/services/daily_notification_worker.dart';
import 'package:workmanager/workmanager.dart';

class DailyNotificationScheduler {
  static const String uniqueTaskName = 'daily_installment_summary_unique';

  static Future<void> initialize() async {
    await Workmanager().initialize(callbackDispatcher);
  }

  static Future<void> scheduleDaily({
    required String languageCode,
  }) async {
    final now = DateTime.now();

    var nextRun = DateTime(
      now.year,
      now.month,
      now.day,
      0,
      5,
    );

    if (!nextRun.isAfter(now)) {
      nextRun = nextRun.add(const Duration(days: 1));
    }

    await Workmanager().registerPeriodicTask(
      uniqueTaskName,
      dailyNotificationTask,
      frequency: const Duration(hours: 24),
      initialDelay: nextRun.difference(now),
      inputData: {
        'languageCode': languageCode,
      },
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
    );
  }
}
