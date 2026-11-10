import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/notifications/data/cubit/notifications_cubit.dart';
import 'package:smart_installment_management/features/notifications/data/cubit/notifications_state.dart';
import 'package:smart_installment_management/features/notifications/presentation/widgets/notification_day_card.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotificationsCubit>().loadNotifications();
    });
  }

  @override
  Widget build(BuildContext context) {
    final localization = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : ColorManager.black,
          ),
        ),
        title: Text(localization.notifications),
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
      ),
      body: BlocBuilder<NotificationsCubit, NotificationsState>(
        builder: (context, state) {
          if (state is NotificationsLoadingState ||
              state is NotificationsInitialState) {
            return Center(
              child: CircularProgressIndicator(
                color: isDark
                    ? ColorManager.darkAccentGreen
                    : ColorManager.primaryColor,
              ),
            );
          }

          if (state is NotificationsErrorState) {
            return _buildMessage(
              icon: Icons.error_outline_rounded,
              message: localization.notificationsLoadError,
              buttonText: localization.retry,
              onPressed: () {
                context.read<NotificationsCubit>().loadNotifications();
              },
            );
          }

          if (state is NotificationsEmptyState) {
            return _buildMessage(
              icon: Icons.notifications_off_outlined,
              message: localization.notificationsEmpty,
            );
          }

          if (state is NotificationsLoadedState) {
            return RefreshIndicator(
              onRefresh: () {
                return context.read<NotificationsCubit>().loadNotifications();
              },
              child: ListView(
                padding: REdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  for (final notification in state.notifications)
                    NotificationDayCard(notification: notification),
                ],
              ),
            );
          }

          return const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String message,
    String? buttonText,
    VoidCallback? onPressed,
  }) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: REdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 58.sp, color: theme.hintColor),
            SizedBox(height: 16.h),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            if (buttonText != null && onPressed != null) ...[
              SizedBox(height: 16.h),
              ElevatedButton(onPressed: onPressed, child: Text(buttonText)),
            ],
          ],
        ),
      ),
    );
  }
}
