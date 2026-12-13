import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/features/backup_restore/data/cubit/backup_restore_cubit.dart';
import 'package:smart_installment_management/features/backup_restore/data/cubit/backup_restore_state.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class BackupRestoreScreen extends StatelessWidget {
  const BackupRestoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _BackupRestoreView();
  }
}

class _BackupRestoreView extends StatelessWidget {
  const _BackupRestoreView();

  Future<bool> _showRestoreConfirmation(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: isDark
              ? ColorManager.darkSurface
              : ColorManager.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
          ),
          icon: Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange,
            size: 40.r,
          ),
          title: Text(
            l10n.restoreBackupPromptTitle,
            textAlign: TextAlign.center,
          ),
          content: Text(
            l10n.restoreBackupPromptDescription,
            textAlign: TextAlign.center,
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: Text(l10n.restore),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final confirmed = await _showRestoreConfirmation(context);

    if (!confirmed || !context.mounted) return;

    context.read<BackupRestoreCubit>().restoreBackup(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return BlocConsumer<BackupRestoreCubit, BackupRestoreState>(
      listenWhen: (previous, current) {
        return previous.status != current.status ||
            previous.isLoading != current.isLoading ||
            previous.message != current.message;
      },
      listener: (context, state) {
        if (state.isLoading) {
          UiUtils.showLoading(context);
        } else {
          UiUtils.hideLoading(context);
        }
        if (state.message != null && !state.isLoading) {
          UiUtils.showToast(state.message!);
        }
      },
      builder: (context, state) {
        final isDark = Theme.of(context).brightness == Brightness.dark;

        final primaryColor = isDark
            ? ColorManager.darkAccentGreen
            : ColorManager.primaryColor;

        final cardBgColor = isDark
            ? ColorManager.darkSurface
            : ColorManager.white;

        final cardBorderColor = isDark
            ? ColorManager.darkSurfaceVariant
            : ColorManager.blueLightTint;

        final secondaryTextColor = isDark
            ? ColorManager.darkMutedText
            : ColorManager.greyDark;

        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.backup_Restore),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: state.isLoading ? null : () => Navigator.pop(context),
            ),
          ),
          body: SafeArea(
            child: Padding(
              padding: REdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    SizedBox(height: 10.h),
                    _buildBackupInfoCard(
                      context: context,
                      state: state,
                      l10n: l10n,
                      cardBgColor: cardBgColor,
                      cardBorderColor: cardBorderColor,
                      primaryColor: primaryColor,
                      secondaryTextColor: secondaryTextColor,
                    ),
                    SizedBox(height: 24.h),
                    _buildBackupTypeCard(
                      context: context,
                      state: state,
                      l10n: l10n,
                      cardBgColor: cardBgColor,
                      cardBorderColor: cardBorderColor,
                      primaryColor: primaryColor,
                    ),
                    SizedBox(height: 36.h),
                    SizedBox(
                      width: double.infinity,
                      height: 52.h,
                      child: ElevatedButton.icon(
                        onPressed: state.isLoading
                            ? null
                            : () {
                                context
                                    .read<BackupRestoreCubit>()
                                    .createBackup();
                              },
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: Text(
                          l10n.createBackup.toUpperCase(),
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 16.h),
                    SizedBox(
                      width: double.infinity,
                      height: 52.h,
                      child: OutlinedButton.icon(
                        onPressed: state.isLoading
                            ? null
                            : () => _restoreBackup(context),
                        icon: const Icon(Icons.settings_backup_restore_rounded),
                        label: Text(
                          l10n.restoreBackup.toUpperCase(),
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 20.h),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBackupInfoCard({
    required BuildContext context,
    required BackupRestoreState state,
    required AppLocalizations l10n,
    required Color cardBgColor,
    required Color cardBorderColor,
    required Color primaryColor,
    required Color secondaryTextColor,
  }) {
    return Container(
      width: double.infinity,
      padding: REdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(24.r),
        border: Border.all(color: cardBorderColor, width: 1.w),
      ),
      child: Column(
        children: [
          Icon(Icons.cloud_done_outlined, size: 60.r, color: primaryColor),
          SizedBox(height: 15.h),
          Text(
            l10n.backup_Restore,
            style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 10.h),
          Text(
            state.lastBackup == null
                ? l10n.noBackupCreatedYet
                : '${l10n.lastBackup}: ${state.lastBackup!.toLocal().toString().split('.').first}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.sp, color: secondaryTextColor),
          ),
          SizedBox(height: 8.h),
          Text(
            state.backupType == 'drive' ? l10n.googleDrive : l10n.localDevice,
            style: TextStyle(fontSize: 12.sp, color: secondaryTextColor),
          ),
        ],
      ),
    );
  }

  Widget _buildBackupTypeCard({
    required BuildContext context,
    required BackupRestoreState state,
    required AppLocalizations l10n,
    required Color cardBgColor,
    required Color cardBorderColor,
    required Color primaryColor,
  }) {
    return Material(
      color: cardBgColor,
      borderRadius: BorderRadius.circular(20.r),
      clipBehavior: Clip.antiAlias,
      child: Container(
        padding: REdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(color: cardBorderColor, width: 1.w),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: REdgeInsets.only(left: 8, bottom: 8, right: 8),
              child: Text(
                l10n.appearance_PREFERENCES,
                style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.bold),
              ),
            ),
            RadioListTile<String>(
              value: 'drive',
              groupValue: state.backupType,
              activeColor: primaryColor,
              onChanged: state.isLoading
                  ? null
                  : (value) {
                      if (value == null) return;
                      context.read<BackupRestoreCubit>().changeBackupType(
                        value,
                      );
                    },
              title: Text(l10n.googleDrive),
              secondary: Icon(Icons.cloud, color: primaryColor),
            ),
            RadioListTile<String>(
              value: 'local',
              groupValue: state.backupType,
              activeColor: primaryColor,
              onChanged: state.isLoading
                  ? null
                  : (value) {
                      if (value == null) return;
                      context.read<BackupRestoreCubit>().changeBackupType(
                        value,
                      );
                    },
              title: Text(l10n.localDevice),
              secondary: Icon(Icons.phone_android, color: primaryColor),
            ),
          ],
        ),
      ),
    );
  }
}
