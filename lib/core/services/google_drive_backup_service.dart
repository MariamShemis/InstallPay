import 'dart:convert';
import 'dart:typed_data';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/googleapis_auth.dart' as auth;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_installment_management/core/firebase/backup_data_service.dart';
import 'package:smart_installment_management/core/firebase/google_sign_in_services.dart';

class GoogleDriveBackupService {
  GoogleDriveBackupService._();

  static const List<String> _scopes = [
    'https://www.googleapis.com/auth/drive.file',
  ];

  static const String _backupTypeKey = 'backup_type_';

  static const Duration _autoBackupInterval = Duration(minutes: 30);

  static bool _isAutoBackupRunning = false;

  // Keep the Drive account in memory after the user signs in manually.
  static GoogleSignInAccount? _cachedDriveAccount;

  static String get _currentUid {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No authenticated user found.');
    }

    return user.uid;
  }

  static String get _fileName => 'install_pay_backup.json';

  static String get _fileIdKey => 'install_pay_backup_file_id_$_currentUid';

  static String get _backupDateKey => 'install_pay_backup_date_$_currentUid';

  static String get _selectedBackupTypeKey => '$_backupTypeKey$_currentUid';

  static String get _lastAutoAttemptKey =>
      'drive_last_auto_attempt_$_currentUid';

  static Future<void> setBackupType(String type) async {
    final preferences = await SharedPreferences.getInstance();

    await preferences.setString(_selectedBackupTypeKey, type);
  }

  static Future<bool> isDriveBackupEnabled() async {
    if (FirebaseAuth.instance.currentUser == null) {
      return false;
    }

    final preferences = await SharedPreferences.getInstance();

    final selectedType = preferences.getString(_selectedBackupTypeKey);

    return selectedType == null || selectedType == 'drive';
  }

  // Interactive authentication.
  // This method runs only when the user requests a manual backup or restore.
  static Future<({drive.DriveApi api, auth.AuthClient client})>
  _getDriveApiForManualAction() async {
    await GoogleSignInServices.initialize();

    GoogleSignInAccount account;

    if (_cachedDriveAccount != null) {
      account = _cachedDriveAccount!;
    } else {
      account = await GoogleSignIn.instance.authenticate();
      _cachedDriveAccount = account;
    }

    var authorization = await account.authorizationClient
        .authorizationForScopes(_scopes);

    if (authorization == null) {
      authorization = await account.authorizationClient.authorizeScopes(
        _scopes,
      );
    }

    _cachedDriveAccount = account;

    final client = authorization.authClient(scopes: _scopes);

    return (api: drive.DriveApi(client), client: client);
  }

  // No Google sign-in UI is allowed in this method.
  // It uses only an account already authenticated manually in this app session.
  static Future<({drive.DriveApi api, auth.AuthClient client})?>
  _getDriveApiSilently() async {
    final account = _cachedDriveAccount;

    if (account == null) {
      return null;
    }

    final authorization = await account.authorizationClient
        .authorizationForScopes(_scopes);

    if (authorization == null) {
      return null;
    }

    final client = authorization.authClient(scopes: _scopes);

    return (api: drive.DriveApi(client), client: client);
  }

  static Future<drive.File?> _findBackupFile(drive.DriveApi api) async {
    final preferences = await SharedPreferences.getInstance();

    final savedFileId = preferences.getString(_fileIdKey);

    if (savedFileId != null && savedFileId.isNotEmpty) {
      try {
        final file = await api.files.get(savedFileId);

        if (file is drive.File && file.trashed != true) {
          return file;
        }
      } catch (_) {
        await preferences.remove(_fileIdKey);
      }
    }

    final response = await api.files.list(
      q: "name = '$_fileName' and trashed = false",
      spaces: 'drive',
      pageSize: 10,
      $fields: 'files(id,name,modifiedTime)',
    );

    final files = response.files;

    if (files == null || files.isEmpty) {
      return null;
    }

    final file = files.first;

    if (file.id != null) {
      await preferences.setString(_fileIdKey, file.id!);
    }

    return file;
  }

  // Manual backup.
  static Future<void> saveBackup(String json) async {
    final session = await _getDriveApiForManualAction();

    try {
      await _saveBackupWithApi(session.api, json);
    } finally {
      session.client.close();
    }
  }

  // Automatic backup.
  // It never starts Google authentication or requests permissions.
  static Future<bool> autoBackupIfConnected() async {
    if (_isAutoBackupRunning) {
      return false;
    }

    if (FirebaseAuth.instance.currentUser == null) {
      return false;
    }

    if (_cachedDriveAccount == null) {
      return false;
    }

    _isAutoBackupRunning = true;

    try {
      final isDriveEnabled = await isDriveBackupEnabled();

      if (!isDriveEnabled) {
        return false;
      }

      final preferences = await SharedPreferences.getInstance();

      final lastAttemptValue = preferences.getString(_lastAutoAttemptKey);

      if (lastAttemptValue != null) {
        final lastAttempt = DateTime.tryParse(lastAttemptValue);

        if (lastAttempt != null &&
            DateTime.now().difference(lastAttempt) < _autoBackupInterval) {
          return false;
        }
      }

      await preferences.setString(
        _lastAutoAttemptKey,
        DateTime.now().toIso8601String(),
      );

      final session = await _getDriveApiSilently();

      if (session == null) {
        return false;
      }

      try {
        final backupJson = await BackupDataService.createBackupJson();

        await _saveBackupWithApi(session.api, backupJson);

        return true;
      } finally {
        session.client.close();
      }
    } catch (_) {
      return false;
    } finally {
      _isAutoBackupRunning = false;
    }
  }

  static Future<void> _saveBackupWithApi(
    drive.DriveApi api,
    String json,
  ) async {
    final bytes = Uint8List.fromList(utf8.encode(json));

    final existingFile = await _findBackupFile(api);

    final media = drive.Media(
      Stream<List<int>>.value(bytes),
      bytes.length,
      contentType: 'application/json',
    );

    drive.File? savedFile;

    if (existingFile != null && existingFile.id != null) {
      savedFile = await api.files.update(
        drive.File(),
        existingFile.id!,
        uploadMedia: media,
      );
    } else {
      savedFile = await api.files.create(
        drive.File(name: _fileName, mimeType: 'application/json'),
        uploadMedia: media,
      );
    }

    if (savedFile.id == null) {
      throw Exception('Google Drive did not return a file ID.');
    }

    final preferences = await SharedPreferences.getInstance();

    await preferences.setString(_fileIdKey, savedFile.id!);

    await preferences.setString(
      _backupDateKey,
      DateTime.now().toIso8601String(),
    );
  }

  // Manual restore.
  static Future<String> readBackup() async {
    final session = await _getDriveApiForManualAction();

    try {
      final file = await _findBackupFile(session.api);

      if (file == null || file.id == null) {
        throw Exception('No Google Drive backup was found.');
      }

      final response = await session.api.files.get(
        file.id!,
        downloadOptions: drive.DownloadOptions.fullMedia,
      );

      if (response is! drive.Media) {
        throw Exception('Unable to download the backup file.');
      }

      final bytes = <int>[];

      await for (final chunk in response.stream) {
        bytes.addAll(chunk);
      }

      if (bytes.isEmpty) {
        throw Exception('Google Drive backup file is empty.');
      }

      return utf8.decode(bytes);
    } finally {
      session.client.close();
    }
  }

  static Future<DateTime?> getLastBackupDate() async {
    final preferences = await SharedPreferences.getInstance();

    final value = preferences.getString(_backupDateKey);

    if (value == null || value.isEmpty) {
      return null;
    }

    return DateTime.tryParse(value);
  }
}
