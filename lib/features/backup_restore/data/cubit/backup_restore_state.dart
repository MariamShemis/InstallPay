
enum BackupRestoreStatus {
  initial,
  loading,
  success,
  error,
  cancelled,
}

class BackupRestoreState {
  final String backupType;
  final DateTime? lastBackup;
  final bool isLoading;
  final BackupRestoreStatus status;
  final String? message;

  const BackupRestoreState({
    this.backupType = 'drive',
    this.lastBackup,
    this.isLoading = false,
    this.status = BackupRestoreStatus.initial,
    this.message,
  });

  BackupRestoreState copyWith({
    String? backupType,
    DateTime? lastBackup,
    bool? isLoading,
    BackupRestoreStatus? status,
    String? message,
    bool clearLastBackup = false,
    bool clearMessage = false,
  }) {
    return BackupRestoreState(
      backupType: backupType ?? this.backupType,
      lastBackup: clearLastBackup ? null : lastBackup ?? this.lastBackup,
      isLoading: isLoading ?? this.isLoading,
      status: status ?? this.status,
      message: clearMessage ? null : message ?? this.message,
    );
  }
}
