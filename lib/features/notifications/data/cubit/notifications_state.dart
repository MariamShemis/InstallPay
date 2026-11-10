import 'package:smart_installment_management/features/notifications/data/model/daily_notification_model.dart';

abstract class NotificationsState {}

class NotificationsInitialState extends NotificationsState {}

class NotificationsLoadingState extends NotificationsState {}

class NotificationsLoadedState extends NotificationsState {
  final List<DailyNotificationModel> notifications;

  NotificationsLoadedState(this.notifications);
}

class NotificationsEmptyState extends NotificationsState {}

class NotificationsErrorState extends NotificationsState {
  final String message;

  NotificationsErrorState(this.message);
}
