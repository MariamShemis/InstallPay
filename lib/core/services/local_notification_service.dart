import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'installment_reminders';
  static const String _channelName = 'Installment Reminders';

  static Future<void> initialize() async {
    const androidSettings = AndroidInitializationSettings('app_icon');

    const settings = InitializationSettings(android: androidSettings);

    await _notifications.initialize(settings: settings);
  }

  static Future<bool> requestPermission() async {
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    final result = await androidPlugin?.requestNotificationsPermission();

    return result ?? true;
  }

  static Future<void> showDailySummary({
    required String title,
    required String message,
  }) async {
    if (message.trim().isEmpty) return;

    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Daily installment payment reminders',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'app_icon',
      largeIcon: const DrawableResourceAndroidBitmap('app_icon'),
      styleInformation: BigTextStyleInformation(message),
    );

    final details = NotificationDetails(android: androidDetails);

    final now = DateTime.now();
    final notificationId = int.parse(
      '${now.year}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}',
    );

    await _notifications.show(
      id: notificationId,
      title: title,
      body: message,
      notificationDetails: details,
    );
  }
}
