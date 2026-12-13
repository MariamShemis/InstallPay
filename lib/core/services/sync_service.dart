import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:smart_installment_management/core/firebase/local_database_service.dart';
import 'package:smart_installment_management/core/services/cloudinary_services.dart';
import 'package:smart_installment_management/core/services/google_drive_backup_service.dart';

class SyncService {
  SyncService._();

  static final SyncService instance = SyncService._();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final LocalDatabaseService _localDatabase = LocalDatabaseService.instance;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  StreamSubscription<User?>? _authSubscription;

  bool _isSyncing = false;
  bool _initialized = false;
  bool _syncRequested = false;
  bool _forceDriveBackupRequested = false;
  bool _backupRestorePaused = false;

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }

  Future<bool> _hasInternetConnection() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return _hasConnection(results);
    } catch (error) {
      debugPrint('Connectivity check error: $error');
      return false;
    }
  }

  Future<void> _scheduleAutoDriveBackup(
    String uid, {
    required bool force,
  }) async {
    await Future<void>.delayed(const Duration(seconds: 30));

    try {
      if (_auth.currentUser?.uid != uid) return;

      final pendingCount = await _localDatabase.getPendingCount(uid: uid);

      if (pendingCount > 0) {
        debugPrint(
          'Google Drive backup postponed. Pending operations: $pendingCount',
        );
        return;
      }

      if (_auth.currentUser?.uid != uid) return;

      final backedUp = await GoogleDriveBackupService.autoBackupIfConnected(
        force: force,
      );

      debugPrint(
        backedUp
            ? 'Google Drive automatic backup completed.'
            : 'Google Drive automatic backup was not completed.',
      );
    } catch (error) {
      debugPrint('Google Drive automatic backup error: $error');
    }
  }

  Future<void> syncPendingOperations({bool forceDriveBackup = false}) async {
    if (_backupRestorePaused) return;
    _syncRequested = true;
    if (forceDriveBackup) {
      _forceDriveBackupRequested = true;
    }
    if (_isSyncing || _backupRestorePaused) return;
    final user = _auth.currentUser;
    if (user == null) {
      _syncRequested = false;
      return;
    }
    _isSyncing = true;
    bool hasSyncedOperations = false;
    try {
      while (_auth.currentUser?.uid == user.uid && !_backupRestorePaused) {
        _syncRequested = false;
        if (!await _hasInternetConnection()) {
          break;
        }
        if (_auth.currentUser?.uid != user.uid || _backupRestorePaused) {
          break;
        }
        final operations = await _localDatabase.getPendingOperations(
          uid: user.uid,
        );
        if (operations.isEmpty) {
          break;
        }
        final changedTypes = <String>{};
        bool syncedInThisRound = false;
        bool operationFailed = false;
        for (final operation in operations) {
          if (_auth.currentUser?.uid != user.uid || _backupRestorePaused) {
            break;
          }
          try {
            await _syncOperation(uid: user.uid, operation: operation);
            if (_auth.currentUser?.uid != user.uid || _backupRestorePaused) {
              break;
            }
            await _localDatabase.markOperationSynced(
              queueId: operation['id'] as int,
            );
            final type = operation['type']?.toString() ?? '';
            if (type.isNotEmpty) {
              changedTypes.add(type);
            }
            syncedInThisRound = true;
            hasSyncedOperations = true;
            debugPrint(
              'Synced ${operation['operation']} '
              '${operation['type']} '
              '${operation['record_id']}',
            );
          } catch (error) {
            debugPrint('Sync operation error: $error');
            await _localDatabase.increaseRetryCount(
              queueId: operation['id'] as int,
              error: error.toString(),
            );
            operationFailed = true;
            break;
          }
        }
        for (final type in changedTypes) {
          await _localDatabase.refreshRecordsStream(uid: user.uid, type: type);
        }
        if (_auth.currentUser?.uid != user.uid || _backupRestorePaused) {
          break;
        }

        if (operationFailed || !syncedInThisRound) {
          break;
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Sync pending operations error: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isSyncing = false;
      if (!_backupRestorePaused && _auth.currentUser?.uid == user.uid) {
        final pendingCount = await _localDatabase.getPendingCount(
          uid: user.uid,
        );
        if (hasSyncedOperations && pendingCount == 0) {
          final forceBackup = _forceDriveBackupRequested;
          _forceDriveBackupRequested = false;
          unawaited(_scheduleAutoDriveBackup(user.uid, force: forceBackup));
        }
        if (_syncRequested) {
          unawaited(
            syncPendingOperations(forceDriveBackup: _forceDriveBackupRequested),
          );
        }
      }
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;

    _initialized = true;

    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      results,
    ) {
      if (_hasConnection(results)) {
        unawaited(syncPendingOperations());
      }
    });

    _authSubscription = _auth.authStateChanges().listen((user) {
      if (user != null) {
        unawaited(syncPendingOperations());
      }
    });

    unawaited(syncPendingOperations());
  }

  Future<void> syncPendingOperationsAndWait() async {
    // Wait for any sync operation that started before this call.
    while (_isSyncing) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('No authenticated user found.');
    }

    await syncPendingOperations();

    // Wait until the current sync operation finishes.
    while (_isSyncing) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    if (_auth.currentUser?.uid != user.uid) {
      throw StateError('The authenticated user has changed.');
    }

    final pendingCount = await _localDatabase.getPendingCount(uid: user.uid);

    if (pendingCount > 0) {
      throw Exception(
        'Restore completed locally, but $pendingCount operations '
        'could not be uploaded to Firebase. Check your connection and retry.',
      );
    }
  }

  Future<void> resumeAfterBackupRestore({bool syncImmediately = true}) async {
    _backupRestorePaused = false;

    if (syncImmediately && _auth.currentUser != null) {
      unawaited(syncPendingOperations());
    }
  }

  Map<String, dynamic> _convertPortableReferencesForFirestore(
    Map<String, dynamic> data, {
    required String uid,
  }) {
    final result = <String, dynamic>{};

    for (final entry in data.entries) {
      result[entry.key] = _convertPortableValue(entry.value, uid: uid);
    }

    return result;
  }

  dynamic _convertPortableValue(dynamic value, {required String uid}) {
    if (value is List) {
      return value
          .map((item) => _convertPortableValue(item, uid: uid))
          .toList();
    }

    if (value is Map) {
      final map = Map<String, dynamic>.from(value);

      if (map['__portable_reference'] == true) {
        final referencePath = map['path']?.toString() ?? '';
        final segments = referencePath.split('/');

        if (segments.length == 4 &&
            segments[0] == 'users' &&
            segments[1] == uid &&
            segments[2] == 'taqseet' &&
            segments[3].isNotEmpty) {
          return _firestore.doc(referencePath);
        }
        return null;
      }

      final result = <String, dynamic>{};

      map.forEach((key, item) {
        result[key] = _convertPortableValue(item, uid: uid);
      });
      return result;
    }
    return value;
  }

  Future<void> _prepareImagesInMap(
    Map<String, dynamic> data, {
    Map<String, String>? uploadedImages,
  }) async {
    uploadedImages ??= {};

    final keys = data.keys.toList();

    for (final key in keys) {
      final value = data[key];

      if (value is Map) {
        final nestedMap = Map<String, dynamic>.from(value);

        await _prepareImagesInMap(nestedMap, uploadedImages: uploadedImages);

        data[key] = nestedMap;
      } else if (value is List) {
        final updatedList = <dynamic>[];

        for (final item in value) {
          if (item is Map) {
            final nestedMap = Map<String, dynamic>.from(item);

            await _prepareImagesInMap(
              nestedMap,
              uploadedImages: uploadedImages,
            );

            updatedList.add(nestedMap);
          } else {
            updatedList.add(item);
          }
        }

        data[key] = updatedList;
      }
    }

    final localPathKeys = data.keys.where((key) {
      final normalizedKey = key.toLowerCase();

      return normalizedKey == 'localimagepath' ||
          normalizedKey.endsWith('localimagepath') ||
          normalizedKey == 'localphotopath' ||
          normalizedKey.endsWith('localphotopath');
    }).toList();

    for (final localPathKey in localPathKeys) {
      final value = data[localPathKey];

      if (value is! String || value.trim().isEmpty) continue;

      final localPath = value.trim();

      if (!_isLocalPath(localPath)) continue;

      final relatedUrlKey = _findRelatedImageUrlKey(data, localPathKey);

      final existingValue = data[relatedUrlKey];
      if (existingValue is String && _isRemoteUrl(existingValue.trim())) {
        continue;
      }

      final imageUrl = await _uploadLocalImage(localPath, uploadedImages);

      data[relatedUrlKey] = imageUrl;
    }

    final imageKeys = data.keys.where((key) {
      final normalizedKey = key.toLowerCase();

      if (normalizedKey.contains('local')) return false;

      return normalizedKey.contains('image') || normalizedKey.contains('photo');
    }).toList();

    for (final key in imageKeys) {
      final value = data[key];

      if (value is! String || value.trim().isEmpty) continue;

      final imageValue = value.trim();

      if (!_isLocalPath(imageValue)) continue;

      final localPathKey = _getLocalPathKey(key);

      if (data[localPathKey] == null ||
          (data[localPathKey] is String &&
              (data[localPathKey] as String).trim().isEmpty)) {
        data[localPathKey] = imageValue;
      }

      final imageUrl = await _uploadLocalImage(imageValue, uploadedImages);

      data[key] = imageUrl;
    }
  }

  bool _isRemoteUrl(String value) {
    final normalized = value.trim().toLowerCase();

    return normalized.startsWith('http://') ||
        normalized.startsWith('https://');
  }

  Future<String> _uploadLocalImage(
    String localPath,
    Map<String, String> uploadedImages,
  ) async {
    final existingUrl = uploadedImages[localPath];

    if (existingUrl != null) {
      return existingUrl;
    }

    final imageFile = File(localPath);

    if (!await imageFile.exists()) {
      throw Exception('Local image file not found: $localPath');
    }

    final imageUrl = await CloudinaryServices.uploadImage(imageFile);

    if (imageUrl.trim().isEmpty) {
      throw Exception('Image upload returned an empty URL.');
    }

    uploadedImages[localPath] = imageUrl;

    return imageUrl;
  }

  String _findRelatedImageUrlKey(
    Map<String, dynamic> data,
    String localPathKey,
  ) {
    final normalizedKey = localPathKey.toLowerCase();

    final candidates = <String>[];

    if (normalizedKey.contains('photo')) {
      candidates.addAll(['photoUrl', 'photo', 'imageUrl', 'image']);
    } else {
      candidates.addAll(['imageUrl', 'image', 'imagePath']);
    }

    for (final candidate in candidates) {
      if (data.containsKey(candidate)) {
        return candidate;
      }
    }

    if (normalizedKey.contains('photo')) {
      return 'photoUrl';
    }

    return 'imageUrl';
  }

  String _getLocalPathKey(String imageKey) {
    final normalizedKey = imageKey.toLowerCase();

    if (normalizedKey.contains('photo')) {
      return 'localPhotoPath';
    }

    return 'localImagePath';
  }

  bool _isLocalPath(String value) {
    final normalized = value.trim().toLowerCase();

    if (normalized.isEmpty) return false;

    if (normalized.startsWith('http://') ||
        normalized.startsWith('https://') ||
        normalized.startsWith('asset:') ||
        normalized.startsWith('data:') ||
        normalized.startsWith('content:') ||
        normalized.startsWith('file:')) {
      return false;
    }

    // لازم تكون القيمة شكلها مسار ملف حقيقي.
    return value.contains('/') || value.contains(r'\');
  }

  Map<String, dynamic> _createFirestoreSafeMap(Map<String, dynamic> data) {
    final result = <String, dynamic>{};

    for (final entry in data.entries) {
      final key = entry.key;
      final normalizedKey = key.toLowerCase();

      if (normalizedKey.contains('localimagepath') ||
          normalizedKey.contains('localphotopath')) {
        continue;
      }

      final value = entry.value;

      if (value is Map) {
        result[key] = _createFirestoreSafeMap(Map<String, dynamic>.from(value));
        continue;
      }

      if (value is List) {
        result[key] = value.map((item) {
          if (item is Map) {
            return _createFirestoreSafeMap(Map<String, dynamic>.from(item));
          }

          return item;
        }).toList();

        continue;
      }

      final isImageField =
          normalizedKey.contains('image') || normalizedKey.contains('photo');

      if (isImageField && value is String && _isLocalPath(value)) {
        continue;
      }

      result[key] = value;
    }

    return result;
  }

  Future<void> pauseForBackupRestore() async {
    _backupRestorePaused = true;

    while (_isSyncing) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  // Future<void> resumeAfterBackupRestore() async {
  //   _backupRestorePaused = false;
  //
  //   if (_auth.currentUser != null) {
  //     unawaited(syncPendingOperations());
  //   }
  // }
  Future<void> _syncOperation({
    required String uid,
    required Map<String, dynamic> operation,
  }) async {
    final recordId = operation['record_id'] as String;
    final operationType = operation['operation'] as String;
    final revision = operation['revision'] as int;
    final recordType = operation['type']?.toString() ?? '';

    final document = _firestore
        .collection('users')
        .doc(uid)
        .collection('taqseet')
        .doc(recordId);

    if (operationType == 'delete') {
      await document.delete();
      return;
    }
    if (operationType != 'save' &&
        operationType != 'import' &&
        operationType != 'restore' &&
        operationType != 'profile_update') {
      throw Exception('Unsupported sync operation: $operationType');
    }
    final payload = operation['payload'];

    if (payload is! Map) {
      throw Exception('Invalid sync payload for record $recordId');
    }

    if (operationType == 'profile_update') {
      final profileData = Map<String, dynamic>.from(payload);

      await _prepareImagesInMap(profileData);

      await _localDatabase.updatePendingOperationPayload(
        queueId: operation['id'] as int,
        revision: revision,
        payload: profileData,
      );

      final firestoreData = _createFirestoreSafeMap(profileData);

      final firestoreReadyData = _convertPortableReferencesForFirestore(
        firestoreData,
        uid: uid,
      );

      firestoreReadyData['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore
          .collection('users')
          .doc(uid)
          .set(firestoreReadyData, SetOptions(merge: true));

      profileData['updatedAt'] = DateTime.now();

      await _localDatabase.saveUserProfile(uid: uid, data: profileData);

      return;
    }
    final localData = Map<String, dynamic>.from(payload);
    final isGroup =
        recordType == 'group' || localData['type']?.toString() == 'group';

    if (isGroup) {
      final incomingTitle = localData['groupTitle']?.toString().trim() ?? '';

      if (incomingTitle.isEmpty) {
        if (operationType == 'import' || operationType == 'restore') {
          throw Exception(
            'Cannot restore group because groupTitle is empty: $recordId',
          );
        }
        final cloudSnapshot = await document.get();

        if (!cloudSnapshot.exists) {
          throw Exception(
            'Cannot sync group because groupTitle is empty: $recordId',
          );
        }

        final cloudData = cloudSnapshot.data();

        final cloudTitle = cloudData?['groupTitle']?.toString().trim() ?? '';

        if (cloudTitle.isEmpty) {
          throw Exception(
            'Both local and cloud group titles are empty: $recordId',
          );
        }

        localData['groupTitle'] = cloudTitle;
      }
    }

    await _prepareImagesInMap(localData);
    await _localDatabase.updatePendingOperationPayload(
      queueId: operation['id'] as int,
      revision: revision,
      payload: localData,
    );
    final firestoreData = _createFirestoreSafeMap(localData);
    final firestoreReadyData = _convertPortableReferencesForFirestore(
      firestoreData,
      uid: uid,
    );

    firestoreReadyData['updatedAt'] = FieldValue.serverTimestamp();
    if (operationType == 'import') {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(document);

        if (snapshot.exists) {
          throw Exception(
            'Import conflict: record $recordId already exists in Firebase.',
          );
        }

        transaction.set(document, firestoreReadyData);
      });
    } else if (operationType == 'restore') {
      // Restore is idempotent.
      // Repeating the operation updates the same document safely.
      await document.set(firestoreReadyData);
    } else {
      await document.set(
        firestoreReadyData,
        SetOptions(merge: true),
      );
    }
    localData['updatedAt'] = DateTime.now();
    await _localDatabase.updateRecordDataAfterSync(
      uid: uid,
      documentId: recordId,
      revision: revision,
      data: localData,
      notify: false,
    );
  }

  Future<String> createNewProject({
    required String uid,
    required double openingCash,
  }) async {
    if (!openingCash.isFinite || openingCash < 0) {
      throw ArgumentError('Invalid opening cash.');
    }
    if (_auth.currentUser?.uid != uid) {
      throw StateError('The authenticated user has changed.');
    }
    final archiveId = await _localDatabase.createNewProject(
      uid: uid,
      openingCash: openingCash,
    );

    // نطلب مزامنة المشروع ونسخة احتياطية إجبارية.
    await syncPendingOperations(forceDriveBackup: true);

    return archiveId;
  }

  Future<void> undoNewProject({
    required String uid,
    required String archiveId,
  }) async {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('The authenticated user has changed.');
    }

    await _localDatabase.undoNewProject(uid: uid, archiveId: archiveId);

    await syncPendingOperations(forceDriveBackup: true);
  }

  Future<void> dispose() async {
    await _connectivitySubscription?.cancel();
    await _authSubscription?.cancel();

    _connectivitySubscription = null;
    _authSubscription = null;

    _initialized = false;
  }
}
