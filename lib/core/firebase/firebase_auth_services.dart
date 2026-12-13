import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:smart_installment_management/core/firebase/local_database_service.dart';
import 'package:smart_installment_management/core/services/cloudinary_services.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/core/services/sync_service.dart';
import 'package:smart_installment_management/features/auth/data/model/login_request.dart';
import 'package:smart_installment_management/features/auth/data/model/register_request.dart';
import 'package:smart_installment_management/features/auth/data/model/user_model.dart';

class FirebaseAuthServices {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static User? get currentFirebaseUser => _auth.currentUser;

  static Future<UserModel> register(RegisterRequest request) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: request.email.trim(),
      password: request.password,
    );

    final firebaseUser = credential.user;

    if (firebaseUser == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'Unable to create user account.',
      );
    }

    final user = UserModel(
      id: firebaseUser.uid,
      name: request.name.trim(),
      phoneNumber: request.phoneNumber.trim(),
      email: request.email.trim(),
      createdAt: DateTime.now(),
    );

    await _firestore
        .collection(UserModel.collectionName)
        .doc(firebaseUser.uid)
        .set(user.toMap());
    await LocalDatabaseService.instance.saveUserProfile(
      uid: firebaseUser.uid,
      data: user.toMap(),
    );
    try {
      await firebaseUser.sendEmailVerification();
    } catch (e) {
      print('Email verification error: $e');
    }

    return user;
  }

  static Future<UserModel> login(LoginRequest request) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: request.email.trim(),
      password: request.password,
    );

    final firebaseUser = credential.user;

    if (firebaseUser == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'Unable to sign in.',
      );
    }

    final document = await _firestore
        .collection(UserModel.collectionName)
        .doc(firebaseUser.uid)
        .get();

    if (!document.exists || document.data() == null) {
      throw FirebaseAuthException(
        code: 'user-data-not-found',
        message: 'User data was not found.',
      );
    }
    final user = UserModel.fromMap({
      ...document.data()!,
      'id': firebaseUser.uid,
      'email': document.data()!['email'] ?? firebaseUser.email ?? '',
    });

    await LocalDatabaseService.instance.saveUserProfile(
      uid: firebaseUser.uid,
      data: user.toMap(),
    );

    return user;
  }


  static Future<UserModel?> getCurrentUser() async {
    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      return null;
    }

    UserModel? cachedUser;

    // قراءة بيانات المستخدم من SQLite أولًا.
    try {
      final cachedData =
      await LocalDatabaseService.instance.getUserProfile(
        uid: firebaseUser.uid,
      );

      if (cachedData != null) {
        cachedUser = UserModel.fromMap({
          ...cachedData,
          'id': firebaseUser.uid,
          'email': cachedData['email'] ?? firebaseUser.email ?? '',
        });
      }
    } catch (error) {
      print('Local user profile read failed: $error');
    }

    // محاولة تحديث بيانات المستخدم من Firebase.
    try {
      final document = await _firestore
          .collection(UserModel.collectionName)
          .doc(firebaseUser.uid)
          .get()
          .timeout(const Duration(seconds: 8));

      if (document.exists && document.data() != null) {
        final data = Map<String, dynamic>.from(document.data()!);

        data['id'] = firebaseUser.uid;
        data['email'] =
            data['email'] ?? firebaseUser.email ?? '';
        data['name'] =
            data['name'] ?? firebaseUser.displayName ?? '';
        data['phoneNumber'] =
            data['phoneNumber'] ??
                data['phone'] ??
                firebaseUser.phoneNumber ??
                '';

        // تنزيل صورة المستخدم وحفظها محليًا.
        await LocalImageService.cacheRemoteImagesInMap(data);

        final user = UserModel.fromMap(data);

        await LocalDatabaseService.instance.saveUserProfile(
          uid: firebaseUser.uid,
          data: user.toMap(),
        );

        return user;
      }
    } catch (error) {
      print('Remote user profile unavailable: $error');
    }

    // لو الإنترنت غير متاح، نستخدم بيانات SQLite.
    if (cachedUser != null) {
      return cachedUser;
    }

    // بيانات Firebase Auth كحل أخير.
    return UserModel(
      id: firebaseUser.uid,
      name: firebaseUser.displayName ?? '',
      email: firebaseUser.email ?? '',
      phoneNumber: firebaseUser.phoneNumber ?? '',
    );
  }

  static Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  static Future<void> logout() async {
    await _auth.signOut();
  }

  static Future<void> sendEmailVerification() async {
    User? user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No authenticated user was found.',
      );
    }

    await user.reload();
    user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No authenticated user was found.',
      );
    }

    if (user.emailVerified) {
      throw FirebaseAuthException(
        code: 'already-verified',
        message: 'Your email is already verified.',
      );
    }

    await user.sendEmailVerification();
  }

  static Future<bool> checkEmailVerified() async {
    User? user = _auth.currentUser;

    if (user == null) {
      return false;
    }

    await user.reload();
    user = _auth.currentUser;

    return user?.emailVerified ?? false;
  }


  static Future<void> updateUserProfile(
      UserModel user, {
        File? imageFile,
      }) async {
    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No authenticated user was found.',
      );
    }

    String? localImagePath = user.localImagePath;

    if (imageFile != null) {
      localImagePath =
      await LocalImageService.saveImageLocally(imageFile);
    }

    final localUser = user.copyWith(
      id: firebaseUser.uid,
      email: firebaseUser.email ?? user.email,
      localImagePath: localImagePath,

      // الصورة الجديدة تظل مسارًا محليًا حتى تتم مزامنتها.
      image: imageFile != null
          ? localImagePath
          : user.image,
    );

    // احفظ التعديل محليًا أولًا.
    await LocalDatabaseService.instance.saveUserProfile(
      uid: firebaseUser.uid,
      data: localUser.toMap(),
    );

    // أضف عملية مزامنة مستقلة للحساب.
    await LocalDatabaseService.instance.enqueueProfileUpdate(
      uid: firebaseUser.uid,
      data: localUser.toMap(),
    );

    // حاول المزامنة. لو مفيش إنترنت، العملية تظل في الطابور.
    unawaited(
      SyncService.instance.syncPendingOperations(),
    );
  }

  static bool get isEmailPasswordAccount {
    final user = _auth.currentUser;

    return user != null &&
        user.providerData.any((provider) => provider.providerId == 'password');
  }

  static Future<void> reauthenticateWithPassword(String currentPassword) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null || user.email == null) {
      throw Exception('No email/password user is currently signed in.');
    }

    final credential = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );

    await user.reauthenticateWithCredential(credential);
  }

  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await reauthenticateWithPassword(currentPassword);

    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No authenticated user was found.',
      );
    }

    await user.updatePassword(newPassword);
  }

  static Future<void> sendVerificationEmail() async {
    await sendEmailVerification();
  }

  static Future<bool> refreshEmailVerification() async {
    return checkEmailVerified();
  }


  static Future<void> deleteAccount({
    String? currentPassword,
  }) async {
    User? user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No authenticated user was found.',
      );
    }

    final uid = user.uid;

    // إعادة التحقق بكلمة المرور لحساب Email/Password.
    if (isEmailPasswordAccount) {
      if (currentPassword == null || currentPassword.trim().isEmpty) {
        throw FirebaseAuthException(
          code: 'wrong-password',
          message: 'Password is required.',
        );
      }

      await reauthenticateWithPassword(currentPassword);
      user = _auth.currentUser;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'user-not-found',
          message: 'No authenticated user was found.',
        );
      }
    }

    // لا يوجد أي شرط متعلق بـ emailVerified.
    await user.delete();

    // حذف بيانات الحساب بعد نجاح الحذف من Firebase Auth.
    try {
      await _firestore
          .collection(UserModel.collectionName)
          .doc(uid)
          .delete();
    } catch (error) {
      print('Firestore user data deletion failed: $error');
    }

    try {
      await LocalDatabaseService.instance.clearUserData(uid: uid);
    } catch (error) {
      print('Local user data deletion failed: $error');
    }
  }

  static Future<bool> getBiometricEnabled() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return false;

    final document = await FirebaseFirestore.instance
        .collection(UserModel.collectionName)
        .doc(user.uid)
        .get();

    return document.data()?['biometricEnabled'] == true;
  }

  static Future<void> setBiometricEnabled(bool enabled) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No authenticated user.');
    }

    await FirebaseFirestore.instance
        .collection(UserModel.collectionName)
        .doc(user.uid)
        .set({'biometricEnabled': enabled}, SetOptions(merge: true));
  }
}
