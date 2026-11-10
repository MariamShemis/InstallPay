
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/backup_data_service.dart';
import 'package:smart_installment_management/core/services/google_drive_backup_service.dart';
import 'package:smart_installment_management/core/services/local_backup_service.dart';
import 'package:smart_installment_management/features/backup_restore/data/cubit/backup_restore_state.dart';

class BackupRestoreCubit extends Cubit<BackupRestoreState> {
  BackupRestoreCubit() : super(const BackupRestoreState());

  Future<void> loadLastBackupDate() async {
    try {
      DateTime? date;

      if (state.backupType == 'drive') {
        date = await GoogleDriveBackupService.getLastBackupDate();
      } else {
        date = await LocalBackupService.getLastBackupDate();
      }

      if (isClosed) return;

      emit(
        state.copyWith(
          lastBackup: date,
          clearLastBackup: date == null,
        ),
      );
    } catch (_) {
      if (isClosed) return;

      emit(state.copyWith(clearLastBackup: true));
    }
  }

  Future<void> changeBackupType(String type) async {
    if (state.isLoading || state.backupType == type) return;

    emit(
      state.copyWith(
        backupType: type,
        clearLastBackup: true,
        status: BackupRestoreStatus.initial,
        clearMessage: true,
      ),
    );

    if (type == 'drive' || type == 'local') {
      await GoogleDriveBackupService.setBackupType(type);
    }

    await loadLastBackupDate();
  }

  Future<void> createBackup() async {
    if (state.isLoading) return;

    emit(
      state.copyWith(
        isLoading: true,
        status: BackupRestoreStatus.loading,
        clearMessage: true,
      ),
    );

    try {
      final backupJson = await BackupDataService.createBackupJson();

      if (state.backupType == 'drive') {
        await GoogleDriveBackupService.saveBackup(backupJson);
      } else {
        final saved = await LocalBackupService.saveBackup(backupJson);

        if (!saved) {
          if (isClosed) return;

          emit(
            state.copyWith(
              isLoading: false,
              status: BackupRestoreStatus.cancelled,
              message: 'Folder selection was cancelled.',
            ),
          );
          return;
        }
      }

      final date = state.backupType == 'drive'
          ? await GoogleDriveBackupService.getLastBackupDate()
          : await LocalBackupService.getLastBackupDate();

      if (isClosed) return;

      emit(
        state.copyWith(
          isLoading: false,
          lastBackup: date ?? DateTime.now(),
          status: BackupRestoreStatus.success,
          message: 'Backup created successfully.',
        ),
      );
    } catch (e) {
      if (isClosed) return;

      emit(
        state.copyWith(
          isLoading: false,
          status: BackupRestoreStatus.error,
          message: _getErrorMessage(e),
        ),
      );
    }
  }

  Future<void> restoreBackup() async {
    if (state.isLoading) return;

    emit(
      state.copyWith(
        isLoading: true,
        status: BackupRestoreStatus.loading,
        clearMessage: true,
      ),
    );

    try {
      String backupJson;

      if (state.backupType == 'drive') {
        backupJson = await GoogleDriveBackupService.readBackup();
      } else {
        backupJson = await LocalBackupService.readBackup();
      }

      await BackupDataService.restoreBackupJson(backupJson);

      if (isClosed) return;

      emit(
        state.copyWith(
          isLoading: false,
          status: BackupRestoreStatus.success,
          message: 'Backup restored successfully.',
        ),
      );
    } catch (e) {
      if (isClosed) return;

      emit(
        state.copyWith(
          isLoading: false,
          status: BackupRestoreStatus.error,
          message: _getErrorMessage(e),
        ),
      );
    }
  }

  String _getErrorMessage(Object error) {
    final message = error.toString();

    if (message.startsWith('Exception: ')) {
      return message.substring('Exception: '.length);
    }

    return message;
  }
}
