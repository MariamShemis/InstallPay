import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/services/google_drive_backup_service.dart';
import 'package:smart_installment_management/core/services/local_notification_service.dart';
import 'package:smart_installment_management/features/main_layout/customers/presentation/view/customers_tab.dart';
import 'package:smart_installment_management/features/main_layout/groups/presentation/view/group_tab.dart';
import 'package:smart_installment_management/features/main_layout/home/presentation/view/home_tab.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/cubit/partner_cubit.dart';
import 'package:smart_installment_management/features/main_layout/partners/presentation/view/partners_tab.dart';
import 'package:smart_installment_management/features/main_layout/profile/presentation/view/Profile_tab.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/cubit/expense/tracker_expense_cubit.dart';
import 'package:smart_installment_management/features/main_layout/tracker/presentation/view/tracker_tab.dart';
import 'package:smart_installment_management/features/notifications/data/services/daily_notification_scheduler.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> with WidgetsBindingObserver {
  int _currentIndex = 0;

  bool _isAutoBackupRunning = false;

  final List<Widget> _screens = [
    const HomeTab(),
    BlocProvider(
      create: (context) => PartnerCubit()..loadPartners(),
      child: PartnersTab(),
    ),
    const GroupTab(),
    const CustomersTab(),
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => TrackerExpenseCubit()..loadRecords()),
      ],
      child: TrackerTab(),
    ),
    ProfileTab(),
  ];

  String? _scheduledLanguageCode;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await LocalNotificationService.requestPermission();

      _runAutomaticBackup();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _runAutomaticBackup();
    }
  }

  Future<void> _runAutomaticBackup() async {
    if (_isAutoBackupRunning) return;

    _isAutoBackupRunning = true;

    try {
      await GoogleDriveBackupService.autoBackupIfConnected();
    } catch (_) {
      // Automatic backup must not interrupt app usage.
    } finally {
      _isAutoBackupRunning = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final languageCode = Localizations.localeOf(context).languageCode;

    if (_scheduledLanguageCode != languageCode) {
      _scheduledLanguageCode = languageCode;

      DailyNotificationScheduler.scheduleDaily(languageCode: languageCode);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: ClipRRect(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24.r),
          topRight: Radius.circular(24.r),
        ),
        child: Container(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.015),
                blurRadius: 15,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border(
              top: BorderSide(
                color: isDark
                    ? const Color(0xFF243444)
                    : const Color(0xFFDFE8FF),
                width: 1.w,
              ),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (index) {
              setState(() {
                _currentIndex = index;
              });
            },
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home_filled),
                label: appLocalizations.home,
              ),
              NavigationDestination(
                icon: const Icon(Icons.handshake_outlined),
                selectedIcon: const Icon(Icons.handshake_rounded),
                label: appLocalizations.partners,
              ),
              NavigationDestination(
                icon: const Icon(Icons.bubble_chart_outlined),
                selectedIcon: const Icon(Icons.bubble_chart),
                label: appLocalizations.groups,
              ),
              NavigationDestination(
                icon: const Icon(Icons.people_outline_rounded),
                selectedIcon: const Icon(Icons.people_alt_rounded),
                label: appLocalizations.customers,
              ),
              NavigationDestination(
                icon: const Icon(Icons.show_chart_rounded),
                selectedIcon: const Icon(Icons.analytics_rounded),
                label: appLocalizations.tracker,
              ),
              NavigationDestination(
                icon: const Icon(Icons.person_outline_rounded),
                selectedIcon: const Icon(Icons.person_rounded),
                label: appLocalizations.profile,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
