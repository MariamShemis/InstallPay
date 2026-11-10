import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/features/notifications/data/cubit/notifications_state.dart';
import 'package:smart_installment_management/features/notifications/data/model/daily_notification_model.dart';
import 'package:smart_installment_management/features/notifications/data/services/daily_notification_history_service.dart';

class NotificationsCubit extends Cubit<NotificationsState> {
  NotificationsCubit() : super(NotificationsInitialState());

  Future<void> loadNotifications() async {
    emit(NotificationsLoadingState());

    try {
      final data = await DailyNotificationHistoryService.getHistory();

      if (data.isEmpty) {
        emit(NotificationsEmptyState());
        return;
      }

      final notifications = <DailyNotificationModel>[];

      for (final item in data) {
        notifications.add(DailyNotificationModel.fromMap(item));
      }

      emit(NotificationsLoadedState(notifications));
    } catch (e) {
      emit(NotificationsErrorState(e.toString()));
    }
  }
}
