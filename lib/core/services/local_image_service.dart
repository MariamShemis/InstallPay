import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class LocalImageService {
  static Future<String> saveImageLocally(File image) async {
    if (!await image.exists()) {
      throw Exception('Selected image does not exist.');
    }

    final imagesDirectory = await _getImagesDirectory();

    final extension = path.extension(image.path).isEmpty
        ? '.jpg'
        : path.extension(image.path);

    final fileName = 'local_${DateTime.now().microsecondsSinceEpoch}$extension';

    final savedImage = await image.copy(
      path.join(imagesDirectory.path, fileName),
    );

    return savedImage.path;
  }

  static Future<String?> downloadAndSaveImage(String? imageUrl) async {
    final url = imageUrl?.trim() ?? '';

    if (url.isEmpty || !isRemoteImage(url)) {
      return null;
    }

    final uri = Uri.tryParse(url);

    if (uri == null) return null;

    final imagesDirectory = await _getImagesDirectory();
    final extension = _getImageExtension(uri);

    final fileName = 'remote_${_stableHash(url)}$extension';
    final savedFile = File(path.join(imagesDirectory.path, fileName));

    if (await savedFile.exists() && await savedFile.length() > 0) {
      return savedFile.path;
    }

    final client = HttpClient();

    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 20));

      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final temporaryFile = File('${savedFile.path}.tmp');
      final sink = temporaryFile.openWrite();

      try {
        await response.pipe(sink);
      } catch (_) {
        await sink.close();

        if (await temporaryFile.exists()) {
          await temporaryFile.delete();
        }

        rethrow;
      }

      if (!await temporaryFile.exists() || await temporaryFile.length() == 0) {
        if (await temporaryFile.exists()) {
          await temporaryFile.delete();
        }

        return null;
      }

      if (await savedFile.exists()) {
        await savedFile.delete();
      }

      await temporaryFile.rename(savedFile.path);

      return savedFile.path;
    } catch (error) {
      debugPrint('Image download failed: $error');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  // تنزيل الصور الموجودة داخل سجل Firebase وحفظ مساراتها المحلية.
  static Future<void> cacheRemoteImagesInMap(Map<String, dynamic> data) async {
    final keys = data.keys.toList();

    for (final key in keys) {
      final value = data[key];

      if (value is Map) {
        final nestedMap = Map<String, dynamic>.from(value);

        await cacheRemoteImagesInMap(nestedMap);

        data[key] = nestedMap;
        continue;
      }

      if (value is List) {
        final updatedList = <dynamic>[];

        for (final item in value) {
          if (item is Map) {
            final nestedMap = Map<String, dynamic>.from(item);

            await cacheRemoteImagesInMap(nestedMap);

            updatedList.add(nestedMap);
          } else {
            updatedList.add(item);
          }
        }

        data[key] = updatedList;
        continue;
      }

      final normalizedKey = key.toLowerCase();

      final isImageField =
          normalizedKey.contains('image') || normalizedKey.contains('photo');

      if (!isImageField || value is! String) continue;

      final imageUrl = value.trim();

      if (!isRemoteImage(imageUrl)) continue;

      final localPathKey = _getLocalPathKey(key);

      final existingLocalPath = data[localPathKey]?.toString().trim() ?? '';

      if (existingLocalPath.isNotEmpty &&
          await File(existingLocalPath).exists()) {
        continue;
      }

      try {
        final downloadedPath = await downloadAndSaveImage(imageUrl);

        if (downloadedPath != null) {
          data[localPathKey] = downloadedPath;
        }
      } catch (error) {
        debugPrint('Failed to cache image for $key: $error');
      }
    }
  }

  static String _getLocalPathKey(String imageKey) {
    if (imageKey.toLowerCase().contains('photo')) {
      return 'localPhotoPath';
    }

    return 'localImagePath';
  }

  static Future<Directory> _getImagesDirectory() async {
    final directory = await getApplicationDocumentsDirectory();

    final imagesDirectory = Directory(path.join(directory.path, 'app_images'));

    if (!await imagesDirectory.exists()) {
      await imagesDirectory.create(recursive: true);
    }

    return imagesDirectory;
  }

  static String _getImageExtension(Uri uri) {
    final extension = path.extension(uri.path).toLowerCase();

    const supportedExtensions = [
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
      '.gif',
      '.bmp',
    ];

    if (supportedExtensions.contains(extension)) {
      return extension;
    }

    return '.jpg';
  }

  static int _stableHash(String value) {
    const int offsetBasis = 2166136261;
    const int prime = 16777619;

    int hash = offsetBasis;

    for (int i = 0; i < value.length; i++) {
      hash ^= value.codeUnitAt(i);
      hash = (hash * prime) & 0xFFFFFFFF;
    }

    return hash;
  }

  static bool isRemoteImage(String value) {
    final uri = Uri.tryParse(value.trim());

    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
  }

  static bool isLocalImage(String? value) {
    if (value == null || value.trim().isEmpty) {
      return false;
    }

    final normalized = value.trim().toLowerCase();

    if (normalized.startsWith('http://') ||
        normalized.startsWith('https://') ||
        normalized.startsWith('asset:') ||
        normalized.startsWith('data:')) {
      return false;
    }

    return true;
  }

  static bool isImageFileAvailable(String? imagePath) {
    if (!isLocalImage(imagePath)) {
      return false;
    }

    return File(imagePath!.trim()).existsSync();
  }

  static ImageProvider<Object>? getImageProvider(String? imagePath) {
    if (imagePath == null || imagePath.trim().isEmpty) {
      return null;
    }

    final value = imagePath.trim();

    if (isLocalImage(value)) {
      final imageFile = File(value);

      if (!imageFile.existsSync()) {
        return null;
      }

      return FileImage(imageFile);
    }

    if (isRemoteImage(value)) {
      return NetworkImage(value);
    }

    return null;
  }

  static ImageProvider<Object>? getRecordImageProvider(
    Map<String, dynamic> record, {
    String remoteKey = 'imageUrl',
  }) {
    final localPathKeys = <String>['localImagePath', 'localPhotoPath'];

    for (final key in localPathKeys) {
      final localPath = record[key]?.toString().trim() ?? '';

      if (localPath.isEmpty) continue;

      if (isImageFileAvailable(localPath)) {
        return FileImage(File(localPath));
      }
    }

    final imageValue = record[remoteKey]?.toString().trim() ?? '';

    if (imageValue.isNotEmpty && isLocalImage(imageValue)) {
      if (isImageFileAvailable(imageValue)) {
        return FileImage(File(imageValue));
      }
    }

    // لا نرجع NetworkImage هنا.
    // عرض الصورة من الشاشة يجب ألا يعتمد على الإنترنت.
    return null;
  }
}
