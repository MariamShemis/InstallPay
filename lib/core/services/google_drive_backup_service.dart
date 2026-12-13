
import 'dart:convert';
import 'dart:typed_data';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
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

  static GoogleSignInAccount? _cachedDriveAccount;

  static String get _currentUid {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No authenticated user found.');
    }

    return user.uid;
  }

  static String get _fileName => 'install_pay_backup.json';

  static String get _selectedDriveEmailKey =>
      'drive_selected_email_$_currentUid';

  static String get _selectedBackupTypeKey =>
      '$_backupTypeKey$_currentUid';

  static String _accountKey(String key, String email) {
    final normalizedEmail = email.trim().toLowerCase();
    final encodedEmail = base64Url.encode(
      utf8.encode(normalizedEmail),
    );

    return '${key}_${_currentUid}_$encodedEmail';
  }

  static String _fileIdKey(String email) {
    return _accountKey('install_pay_backup_file_id', email);
  }

  static String _backupDateKey(String email) {
    return _accountKey('install_pay_backup_date', email);
  }

  static String _lastAutoAttemptKey(String email) {
    return _accountKey('drive_last_auto_attempt', email);
  }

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

  static Future<void> _initializeGoogleSignIn() async {
    await GoogleSignInServices.initialize();
  }

  static Future<String?> getSelectedDriveEmail() async {
    if (FirebaseAuth.instance.currentUser == null) {
      return null;
    }

    final preferences = await SharedPreferences.getInstance();

    final email = preferences.getString(_selectedDriveEmailKey);

    if (email == null || email.trim().isEmpty) {
      return null;
    }

    return email;
  }

  static Future<void> _saveSelectedDriveEmail(String email) async {
    final preferences = await SharedPreferences.getInstance();

    await preferences.setString(
      _selectedDriveEmailKey,
      email.trim().toLowerCase(),
    );
  }

  // اختيار حساب Google يدويًا.
  // لا يغيّر حساب Firebase المستخدم في التطبيق.
  static Future<GoogleSignInAccount> _chooseDriveAccount() async {
    await _initializeGoogleSignIn();

    final account = await GoogleSignIn.instance.authenticate();

    return account;
  }

  // إنشاء جلسة Drive يدوية للنسخ أو الاستعادة.
  static Future<({
  drive.DriveApi api,
  auth.AuthClient client,
  String email,
  })> _getDriveApiForManualAction({
    required bool saveSelectedAccount,
  }) async {
    final account = await _chooseDriveAccount();

    final authorization = await account.authorizationClient
        .authorizationForScopes(_scopes) ??
        await account.authorizationClient.authorizeScopes(_scopes);

    final client = authorization.authClient(scopes: _scopes);

    _cachedDriveAccount = account;

    if (saveSelectedAccount) {
      await _saveSelectedDriveEmail(account.email);
    }

    return (
    api: drive.DriveApi(client),
    client: client,
    email: account.email,
    );
  }

  // إنشاء جلسة Drive تلقائية دون طلب صلاحيات جديدة.
  // لا يسمح باستخدام Gmail مختلف عن البريد المحفوظ.
  static Future<({
  drive.DriveApi api,
  auth.AuthClient client,
  String email,
  })?> _getDriveApiSilently(String savedEmail) async {
    final normalizedSavedEmail = savedEmail.trim().toLowerCase();

    if (normalizedSavedEmail.isEmpty) {
      return null;
    }

    await _initializeGoogleSignIn();

    GoogleSignInAccount? account = _cachedDriveAccount;

    if (account == null ||
        account.email.trim().toLowerCase() != normalizedSavedEmail) {
      account = await GoogleSignIn.instance
          .attemptLightweightAuthentication();
    }

    if (account == null) {
      return null;
    }

    final normalizedCurrentEmail = account.email.trim().toLowerCase();

    if (normalizedCurrentEmail != normalizedSavedEmail) {
      _cachedDriveAccount = null;
      return null;
    }

    final authorization = await account.authorizationClient
        .authorizationForScopes(_scopes);

    if (authorization == null) {
      return null;
    }

    _cachedDriveAccount = account;

    final client = authorization.authClient(scopes: _scopes);

    return (
    api: drive.DriveApi(client),
    client: client,
    email: normalizedCurrentEmail,
    );
  }

  static Future<drive.File?> _findBackupFile(
      drive.DriveApi api,
      String email,
      ) async {
    final preferences = await SharedPreferences.getInstance();

    final fileIdKey = _fileIdKey(email);

    final savedFileId = preferences.getString(fileIdKey);

    if (savedFileId != null && savedFileId.isNotEmpty) {
      try {
        final file = await api.files.get(savedFileId);

        if (file is drive.File && file.trashed != true) {
          return file;
        }
      } catch (_) {
        await preferences.remove(fileIdKey);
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
      await preferences.setString(fileIdKey, file.id!);
    }

    return file;
  }

  // إنشاء نسخة احتياطية يدوية.
  // الحساب المختار هنا يصبح حساب النسخ التلقائي.
  static Future<void> saveBackup(String json) async {
    final session = await _getDriveApiForManualAction(
      saveSelectedAccount: true,
    );

    try {
      await _saveBackupWithApi(
        session.api,
        json,
        session.email,
      );
    } finally {
      session.client.close();
    }
  }

  static Future<bool> autoBackupIfConnected({
    bool force = false,
  }) async {
    if (_isAutoBackupRunning) {
      return false;
    }

    if (FirebaseAuth.instance.currentUser == null) {
      return false;
    }

    _isAutoBackupRunning = true;

    try {
      final isDriveEnabled = await isDriveBackupEnabled();

      if (!isDriveEnabled) {
        return false;
      }

      final savedEmail = await getSelectedDriveEmail();

      if (savedEmail == null || savedEmail.isEmpty) {
        debugPrint('No selected Google Drive account.');
        return false;
      }

      final preferences = await SharedPreferences.getInstance();

      // نعتمد على تاريخ آخر نسخة ناجحة، وليس آخر محاولة.
      final lastBackupValue = preferences.getString(
        _backupDateKey(savedEmail),
      );

      if (!force && lastBackupValue != null) {
        final lastBackupDate = DateTime.tryParse(lastBackupValue);

        if (lastBackupDate != null &&
            DateTime.now().difference(lastBackupDate) <
                _autoBackupInterval) {
          return false;
        }
      }

      final session = await _getDriveApiSilently(savedEmail);

      if (session == null) {
        debugPrint('Unable to establish Google Drive session.');
        return false;
      }

      try {
        final backupJson = await BackupDataService.createBackupJson();

        await _saveBackupWithApi(
          session.api,
          backupJson,
          session.email,
        );

        debugPrint('Google Drive backup uploaded successfully.');

        return true;
      } finally {
        session.client.close();
      }
    } catch (error, stackTrace) {
      debugPrint('Automatic Google Drive backup failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      return false;
    } finally {
      _isAutoBackupRunning = false;
    }
  }

  static Future<void> _saveBackupWithApi(
      drive.DriveApi api,
      String json,
      String email,
      ) async {
    final bytes = Uint8List.fromList(utf8.encode(json));

    final existingFile = await _findBackupFile(api, email);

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
        drive.File(
          name: _fileName,
          mimeType: 'application/json',
        ),
        uploadMedia: media,
      );
    }

    if (savedFile.id == null) {
      throw Exception('Google Drive did not return a file ID.');
    }

    final preferences = await SharedPreferences.getInstance();

    await preferences.setString(
      _fileIdKey(email),
      savedFile.id!,
    );

    await preferences.setString(
      _backupDateKey(email),
      DateTime.now().toIso8601String(),
    );
  }

  // استعادة نسخة من الحساب الذي يختاره المستخدم.
  // اختيار حساب الاستعادة لا يغيّر حساب النسخ التلقائي.
  static Future<String?> pickBackupFile(BuildContext context) async {
    final session = await _getDriveApiForManualAction(
      saveSelectedAccount: false,
    );

    try {
      final response = await session.api.files.list(
        q: "name contains 'install_pay_backup' and trashed = false",
        spaces: 'drive',
        pageSize: 100,
        orderBy: 'modifiedTime desc',
        $fields: 'files(id,name,modifiedTime,size)',
      );

      final files = response.files ?? [];

      if (files.isEmpty) {
        throw Exception('No Google Drive backup files were found.');
      }

      if (!context.mounted) return null;

      final selectedFile = await showDialog<drive.File>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Choose backup file'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: files.length,
                itemBuilder: (context, index) {
                  final file = files[index];

                  final modifiedDate = file.modifiedTime?.toLocal();

                  return ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: Text(file.name ?? 'Backup ${index + 1}'),
                    subtitle: Text(
                      modifiedDate == null
                          ? 'Unknown date'
                          : modifiedDate.toString().split('.').first,
                    ),
                    onTap: () {
                      Navigator.pop(dialogContext, file);
                    },
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      );

      if (selectedFile == null || selectedFile.id == null) {
        return null;
      }

      final downloadedFile = await session.api.files.get(
        selectedFile.id!,
        downloadOptions: drive.DownloadOptions.fullMedia,
      );

      if (downloadedFile is! drive.Media) {
        throw Exception('Unable to download the selected backup file.');
      }

      final bytes = <int>[];

      await for (final chunk in downloadedFile.stream) {
        bytes.addAll(chunk);
      }

      if (bytes.isEmpty) {
        throw Exception('The selected backup file is empty.');
      }

      return utf8.decode(bytes);
    } finally {
      session.client.close();
    }
  }

  static Future<DateTime?> getLastBackupDate() async {
    final email = await getSelectedDriveEmail();

    if (email == null) {
      return null;
    }

    final preferences = await SharedPreferences.getInstance();

    final value = preferences.getString(_backupDateKey(email));

    if (value == null || value.isEmpty) {
      return null;
    }

    return DateTime.tryParse(value);
  }
}
