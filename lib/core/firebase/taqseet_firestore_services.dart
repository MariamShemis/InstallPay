import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:smart_installment_management/core/firebase/local_database_service.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/core/services/sync_service.dart';

class TaqseetFirestoreServices {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static final LocalDatabaseService _localDatabase =
      LocalDatabaseService.instance;

  static const int _cloudPageSize = 200;
  static const int defaultLocalPageSize = 20;

  static String get _currentUid {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No authenticated user found.');
    }

    return user.uid;
  }

  static CollectionReference<Map<String, dynamic>> _taqseetCollection(
    String uid,
  ) {
    return _firestore.collection('users').doc(uid).collection('taqseet');
  }

  static Future<String> saveRecord({
    required String type,
    required Map<String, dynamic> data,
    String? documentId,
  }) async {
    final uid = _currentUid;

    final id = await _localDatabase.saveRecord(
      uid: uid,
      type: type,
      data: data,
      documentId: documentId,
    );

    unawaited(SyncService.instance.syncPendingOperations());

    return id;
  }

  static Future<void> savePartnerSummary({
    required Map<String, dynamic> data,
  }) async {
    await saveRecord(
      type: 'partner_summary',
      documentId: 'application_capital_summary',
      data: data,
    );
  }

  static final Map<String, Future<void>> _activeSyncs = {};

  static Future<void> syncFromCloud({required String type}) async {
    final uid = _currentUid;
    final syncKey = '${uid}_$type';

    final existingSync = _activeSyncs[syncKey];

    if (existingSync != null) {
      await existingSync;
      return;
    }

    final syncFuture = _performCloudSync(uid: uid, type: type);

    _activeSyncs[syncKey] = syncFuture;

    try {
      await syncFuture;
    } finally {
      if (identical(_activeSyncs[syncKey], syncFuture)) {
        _activeSyncs.remove(syncKey);
      }
    }
  }

  static Future<void> _performCloudSync({
    required String uid,
    required String type,
  }) async {
    final collection = _taqseetCollection(uid);

    QueryDocumentSnapshot<Map<String, dynamic>>? lastDocument;

    bool hasChanges = false;

    try {
      while (true) {
        if (FirebaseAuth.instance.currentUser?.uid != uid) {
          return;
        }

        Query<Map<String, dynamic>> query = collection
            .where('type', isEqualTo: type)
            .orderBy(FieldPath.documentId)
            .limit(_cloudPageSize);

        if (lastDocument != null) {
          query = query.startAfterDocument(lastDocument);
        }

        final snapshot = await query.get();

        if (FirebaseAuth.instance.currentUser?.uid != uid) {
          return;
        }

        if (snapshot.docs.isEmpty) {
          break;
        }

        for (final document in snapshot.docs) {
          if (FirebaseAuth.instance.currentUser?.uid != uid) {
            return;
          }

          final remoteData = Map<String, dynamic>.from(document.data());

          // تنزيل الصور لا يمنع حفظ السجل لو فشل.
          await LocalImageService.cacheRemoteImagesInMap(remoteData);

          if (FirebaseAuth.instance.currentUser?.uid != uid) {
            return;
          }

          await _localDatabase.upsertRemoteRecord(
            uid: uid,
            documentId: document.id,
            type: type,
            data: remoteData,
            notify: false,
          );

          hasChanges = true;
        }

        lastDocument = snapshot.docs.last;

        if (snapshot.docs.length < _cloudPageSize) {
          break;
        }
      }

      if (hasChanges && FirebaseAuth.instance.currentUser?.uid == uid) {
        await _localDatabase.refreshRecordsStream(uid: uid, type: type);
      }
    } catch (error) {
      debugPrint('Cloud sync failed for $type: $error');
      rethrow;
    }
  }

  static Future<void> deleteRecord({
    required String documentId,
    String? type,
  }) async {
    final uid = _currentUid;

    final localRecord = await _localDatabase.getRecord(
      uid: uid,
      documentId: documentId,
    );

    final recordType = type ?? localRecord?['type']?.toString();

    if (recordType == null || recordType.isEmpty) {
      throw Exception('Record not found locally or record type is missing.');
    }

    if (localRecord == null) {
      throw Exception('Record not found.');
    }

    if (localRecord['type']?.toString() != recordType) {
      throw Exception(
        'Record type does not '
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        ''
        'match.',
      );
    }

    await _localDatabase.deleteRecord(
      uid: uid,
      documentId: documentId,
      type: recordType,
    );

    unawaited(SyncService.instance.syncPendingOperations());
  }

  static Stream<List<Map<String, dynamic>>> localRecordsStream({
    required String type,
  }) {
    return _localDatabase.watchRecords(uid: _currentUid, type: type);
  }

  static Future<Map<String, dynamic>?> getLocalRecord({
    required String documentId,
  }) {
    return _localDatabase.getRecord(uid: _currentUid, documentId: documentId);
  }

  static Future<List<Map<String, dynamic>>> getLocalRecordsPage({
    required String type,
    int limit = defaultLocalPageSize,
    int offset = 0,
  }) {
    return _localDatabase.getRecordsPage(
      uid: _currentUid,
      type: type,
      limit: limit,
      offset: offset,
    );
  }

  // إرجاع العدد الكلي دون تحميل السجلات.
  static Future<int> getLocalRecordsCount({required String type}) {
    return _localDatabase.getRecordsCount(uid: _currentUid, type: type);
  }

  // Stream قديم للتوافق مع الملفات التي لم تنتقل إلى Pagination.
  static Stream<QuerySnapshot<Map<String, dynamic>>> recordsStream({
    required String type,
  }) {
    return _taqseetCollection(
      _currentUid,
    ).where('type', isEqualTo: type).snapshots();
  }

  static Future<DocumentSnapshot<Map<String, dynamic>>> getRecord({
    required String documentId,
  }) {
    return _taqseetCollection(_currentUid).doc(documentId).get();
  }

  static Future<List<Map<String, dynamic>>> getLocalRecords({
    required String type,
  }) {
    return _localDatabase.getRecords(uid: _currentUid, type: type);
  }

  static Future<String> createNewProject({required double openingCash}) async {
    final uid = _currentUid;

    if (!openingCash.isFinite || openingCash < 0) {
      throw ArgumentError('Invalid opening cash.');
    }

    final archiveId = await SyncService.instance.createNewProject(
      uid: uid,
      openingCash: openingCash,
    );

    return archiveId;
  }

  static Future<void> undoNewProject({required String archiveId}) async {
    final uid = _currentUid;

    await SyncService.instance.undoNewProject(uid: uid, archiveId: archiveId);
  }

  static Future<Map<String, dynamic>?> getLocalProjectState() async {
    final uid = _currentUid;

    await _localDatabase.ensureProjectStateRecord(uid: uid);

    try {
      await syncFromCloud(type: 'project_state');
    } catch (error) {
      debugPrint('Project state sync failed: $error');
    }

    return _localDatabase.getProjectState(uid: uid);
  }

  static Future<void> syncProjectState() async {
    final uid = _currentUid;

    await _localDatabase.ensureProjectStateRecord(uid: uid);

    try {
      await syncFromCloud(type: 'project_state');
    } catch (error) {
      debugPrint('Project state initial sync failed: $error');
    }
  }

  static Future<List<Map<String, dynamic>>> getProjectArchives() async {
    try {
      // تنزيل كل أرشيفات المشاريع من Firebase إلى SQLite.
      await syncFromCloud(type: 'project_archive');
    } catch (error) {
      debugPrint('Project archives cloud sync failed: $error');
    }

    // عرض الأرشيفات المحلية حتى لو الإنترنت غير متاح.
    return _localDatabase.getRecords(uid: _currentUid, type: 'project_archive');
  }

  static Future<void> deleteProjectArchives({
    required List<String> archiveIds,
  }) async {
    if (archiveIds.isEmpty) return;

    final uid = _currentUid;

    await _localDatabase.deleteProjectArchives(
      uid: uid,
      archiveIds: archiveIds,
    );

    await SyncService.instance.syncPendingOperations();
  }
}
