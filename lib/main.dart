import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/cubits/currency/currency_cubit.dart';
import 'package:smart_installment_management/core/cubits/language/language_cubit.dart';
import 'package:smart_installment_management/core/firebase/local_database_service.dart';
import 'package:smart_installment_management/core/services/local_notification_service.dart';
import 'package:smart_installment_management/core/services/session_services.dart';
import 'package:smart_installment_management/core/services/sync_service.dart';
import 'package:smart_installment_management/core/theme/cubit/theme_cubit.dart';
import 'package:smart_installment_management/features/auth/data/cubit/auth_cubit.dart';
import 'package:smart_installment_management/features/notifications/data/services/daily_notification_scheduler.dart';
import 'package:smart_installment_management/firebase_options.dart';
import 'package:smart_installment_management/smart_instalment_management.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalDatabaseService.instance.initialize();
  await SessionServices.init();

  final themeCubit = ThemeCubit();
  await themeCubit.loadTheme();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await SyncService.instance.initialize();

  try {
    await LocalNotificationService.initialize();
  } catch (e) {
    debugPrint('Local Notification Initialization Error: $e');
  }

  try {
    await DailyNotificationScheduler.initialize();
  } catch (e) {
    debugPrint('WorkManager Initialization Error: $e');
  }

  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (context) => CurrencyCubit()),
        BlocProvider(create: (context) => AuthCubit()),
        BlocProvider(create: (context) => LanguageCubit()),
      ],
      child: BlocProvider.value(
        value: themeCubit,
        child: const SmartInstalmentManagement(),
      ),
    ),
  );
}
