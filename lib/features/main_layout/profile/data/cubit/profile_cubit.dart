import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/firebase_auth_services.dart';
import 'package:smart_installment_management/core/firebase/local_database_service.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/features/auth/data/model/user_model.dart';
import 'package:smart_installment_management/features/main_layout/profile/data/cubit/profile_state.dart';

class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit() : super(ProfileInitialState());

  static ProfileCubit get(context) => BlocProvider.of(context);

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _profileSubscription;

  bool _hasCachedProfile = false;

  Future<void> listenProfile() async {
    if (isClosed) return;

    final currentUser = FirebaseAuthServices.currentFirebaseUser;

    if (currentUser == null) {
      emit(ProfileErrorState('No authenticated user was found.'));
      return;
    }

    await _profileSubscription?.cancel();

    _hasCachedProfile = false;

    emit(ProfileLoadingState());

    try {
      final cachedData = await LocalDatabaseService.instance.getUserProfile(
        uid: currentUser.uid,
      );

      if (isClosed) return;

      if (cachedData != null) {
        final cachedUser = UserModel.fromMap({
          ...cachedData,
          'id': currentUser.uid,
          'email': cachedData['email'] ?? currentUser.email ?? '',
        });

        _hasCachedProfile = true;
        emit(ProfileLoadedState(cachedUser));
      }
    } catch (error) {
      // Continue with Firestore.
    }

    if (isClosed) return;

    _profileSubscription = FirebaseFirestore.instance
        .collection(UserModel.collectionName)
        .doc(currentUser.uid)
        .snapshots()
        .listen(
          (document) async {
            if (isClosed) return;

            if (!document.exists || document.data() == null) {
              if (!_hasCachedProfile && !isClosed) {
                emit(ProfileErrorState('User profile was not found.'));
              }
              return;
            }

            final userData = Map<String, dynamic>.from(document.data()!);

            userData['id'] = currentUser.uid;
            userData['email'] = userData['email'] ?? currentUser.email ?? '';

            try {
              // Download the profile image and save its local path.
              await LocalImageService.cacheRemoteImagesInMap(userData);

              if (isClosed) return;

              final user = UserModel.fromMap(userData);

              await LocalDatabaseService.instance.saveUserProfile(
                uid: currentUser.uid,
                data: user.toMap(),
              );

              if (isClosed) return;

              _hasCachedProfile = true;
              emit(ProfileLoadedState(user));
            } catch (error) {
              // Keep the profile available even if image caching fails.
              if (isClosed) return;

              final user = UserModel.fromMap(userData);

              emit(ProfileLoadedState(user));
            }
          },
          onError: (error) {
            if (isClosed) return;

            if (!_hasCachedProfile) {
              emit(
                ProfileErrorState('Unable to load profile. Please try again.'),
              );
            }
          },
        );
  }

  Future<void> logout() async {
    if (isClosed) return;

    emit(ProfileLogoutLoadingState());

    try {
      await _profileSubscription?.cancel();
      await FirebaseAuthServices.logout();

      if (!isClosed) {
        emit(ProfileLogoutSuccessState());
      }
    } on FirebaseAuthException catch (e) {
      if (!isClosed) {
        emit(ProfileLogoutErrorState(_getErrorMessage(e)));
      }
    } catch (_) {
      if (!isClosed) {
        emit(ProfileLogoutErrorState('Unable to log out. Please try again.'));
      }
    }
  }

  String _getErrorMessage(FirebaseAuthException exception) {
    switch (exception.code) {
      case 'network-request-failed':
        return 'Please check your internet connection.';
      case 'user-not-found':
        return 'No authenticated user was found.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }

  @override
  Future<void> close() async {
    await _profileSubscription?.cancel();
    return super.close();
  }
}
