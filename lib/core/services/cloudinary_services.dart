import 'dart:io';

import 'package:dio/dio.dart';

class CloudinaryServices {
  static const String cloudName = 'kyl67cpo';
  static const String uploadPreset = 'InStall-Pay';

  static Future<String> uploadImage(File image) async {
    if (!await image.exists()) {
      throw Exception('Image file does not exist.');
    }

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 60),
      ),
    );

    try {
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(image.path),
        'upload_preset': uploadPreset,
      });

      final response = await dio.post(
        'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
        data: formData,
      );

      final responseData = response.data;

      if (responseData is Map &&
          responseData['secure_url'] is String) {
        return responseData['secure_url'] as String;
      }

      throw Exception('Cloudinary did not return an image URL.');
    } on DioException catch (error) {
      throw Exception(
        'Image upload failed: ${error.message ?? 'Unknown error'}',
      );
    } finally {
      dio.close();
    }
  }
}