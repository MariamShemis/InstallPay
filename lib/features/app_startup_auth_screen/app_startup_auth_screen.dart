
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:smart_installment_management/core/routes/app_routes.dart';
import 'package:smart_installment_management/features/app_startup_auth_screen/app_lock_screen.dart';

class AppStartupAuthScreen extends StatefulWidget {
  const AppStartupAuthScreen({super.key});

  @override
  State<AppStartupAuthScreen> createState() =>
      _AppStartupAuthScreenState();
}

class _AppStartupAuthScreenState
    extends State<AppStartupAuthScreen> {
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkBiometric();
    });
  }

  Future<void> _checkBiometric() async {
    bool hasBiometric = false;

    try {
      final isSupported = await _auth.isDeviceSupported();
      final canCheckBiometrics = await _auth.canCheckBiometrics;
      final availableBiometrics =
      await _auth.getAvailableBiometrics();

      hasBiometric = isSupported &&
          canCheckBiometrics &&
          availableBiometrics.isNotEmpty;
    } catch (_) {
      hasBiometric = false;
    }

    if (!mounted) return;

    if (hasBiometric) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => const AppLockScreen(),
        ),
      );
    } else {
      Navigator.of(context).pushReplacementNamed(
        AppRoutes.splashScreen,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: const Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
