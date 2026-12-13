
import 'package:flutter/services.dart';

class LocalBackupService {
  LocalBackupService._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.smart_installment_management/local_backup',
  );

  static Future<String?> selectDirectory() async {
    return await _channel.invokeMethod<String>('selectDirectory');
  }

  static Future<bool> saveBackup(String json) async {
    try {
      await _writeBackup(json);
      return true;
    } on PlatformException catch (e) {
      if (!_needsDirectorySelection(e)) rethrow;

      final selectedDirectory = await selectDirectory();

      if (selectedDirectory == null) return false;

      await _writeBackup(json);
      return true;
    }
  }

  static Future<void> _writeBackup(String json) async {
    await _channel.invokeMethod('writeBackup', {'json': json});
  }

  // قراءة النسخة المحفوظة في مجلد النسخ الاحتياطي المعتاد.
  static Future<String> readBackup() async {
    try {
      final result = await _channel.invokeMethod<String>('readBackup');

      if (result == null || result.trim().isEmpty) {
        throw Exception('Backup file is empty.');
      }

      return result;
    } on PlatformException catch (e) {
      if (!_needsDirectorySelection(e)) rethrow;

      final selectedDirectory = await selectDirectory();

      if (selectedDirectory == null) {
        throw Exception('Directory selection was cancelled.');
      }

      final result = await _channel.invokeMethod<String>('readBackup');

      if (result == null || result.trim().isEmpty) {
        throw Exception('Backup file is empty.');
      }

      return result;
    }
  }

  // اختيار ملف نسخة احتياطية وصلك من جهاز آخر.
  static Future<String?> pickBackupFile() async {
    try {
      final result = await _channel.invokeMethod<String>(
        'pickBackupFile',
      );

      if (result == null) return null;

      if (result.trim().isEmpty) {
        throw Exception('The selected backup file is empty.');
      }

      return result;
    } on PlatformException catch (e) {
      throw Exception(
        e.message ?? 'Could not read the selected backup file.',
      );
    }
  }

  static Future<DateTime?> getLastBackupDate() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getBackupInfo',
      );
      if (result == null || result['exists'] != true) return null;
      final lastModified = result['lastModified'];
      if (lastModified is! num || lastModified <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(
        lastModified.toInt(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearBackupLocation() async {
    await _channel.invokeMethod<bool>('clearBackupLocation');
  }

  static bool _needsDirectorySelection(PlatformException error) {
    final message = (error.message ?? '').toLowerCase();

    return message.contains('directory') ||
        message.contains('accessible') ||
        message.contains('writable');
  }
}
