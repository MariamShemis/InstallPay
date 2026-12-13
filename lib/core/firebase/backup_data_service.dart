import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:smart_installment_management/core/firebase/local_database_service.dart';
import 'package:smart_installment_management/core/services/sync_service.dart';

class BackupDataService {
  BackupDataService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static final LocalDatabaseService _localDatabase =
      LocalDatabaseService.instance;

  static const int _formatVersion = 2;

  static String get _currentUid {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No authenticated user found.');
    }

    return user.uid;
  }

  static CollectionReference<Map<String, dynamic>> _collection(String uid) {
    return _firestore.collection('users').doc(uid).collection('taqseet');
  }

  static bool _isExcludedRecord(String id, String type) {
    final normalizedType = type.trim().toLowerCase();

    return normalizedType == 'profile' ||
        normalizedType == 'user_profile' ||
        normalizedType == 'user_profiles';
  }

  static Future<String> createBackupJson() async {
    final uid = _currentUid;

    await _localDatabase.ensureProjectStateRecord(uid: uid);

    final localRecords = await _localDatabase.getAllRecords(uid: uid);

    final records = <Map<String, dynamic>>[];

    for (final record in localRecords) {
      final id = record['id']?.toString();

      if (id == null || id.isEmpty) continue;

      final rawData = record['data'];

      if (rawData is! Map) continue;

      final data = Map<String, dynamic>.from(rawData);

      final type = record['type']?.toString() ?? data['type']?.toString() ?? '';

      if (type.isEmpty || _isExcludedRecord(id, type)) {
        continue;
      }

      data['type'] = type;

      records.add({'id': id, 'type': type, 'data': _encodeValue(data)});
    }

    final backup = <String, dynamic>{
      'formatVersion': _formatVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'records': records,
    };

    return jsonEncode(backup);
  }

  static String _normalizeText(dynamic value) {
    if (value == null) return '';

    var result = value.toString().trim().toLowerCase();

    result = result
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll('\u0640', '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ');

    return result;
  }

  static String? _semanticKey(String type, Map<String, dynamic> data) {
    final normalizedType = type.trim().toLowerCase();

    switch (normalizedType) {
      case 'customer':
        return _nameSemanticKey('customer', data['customerName']);

      case 'partner':
        return _nameSemanticKey('partner', data['name']);

      case 'group':
        return _nameSemanticKey('group', data['groupTitle']);

      case 'tracker':
      case 'personal_tracker':
        return _nameSemanticKey(normalizedType, data['personName']);

      default:
        return null;
    }
  }

  static String? _nameSemanticKey(String type, dynamic value) {
    if (value == null) return null;

    final name = value.toString();

    if (name.trim().isEmpty) return null;

    // مقارنة حرفية للاسم، دون تطبيع أو تغيير الحروف.
    return '$type|$name';
  }

  static Future<int> restoreBackupJson(String jsonString) async {
    final currentUid = _currentUid;

    // 1. Validate the backup before modifying any data.
    final decoded = jsonDecode(jsonString);

    if (decoded is! Map) {
      throw Exception('Invalid backup file.');
    }

    final version = decoded['formatVersion'];

    if (version != 1 && version != 2) {
      throw Exception('Unsupported backup file version.');
    }

    final rawRecords = decoded['records'];

    if (rawRecords is! List) {
      throw Exception('Backup data is incomplete.');
    }

    final recordsToRestore = <Map<String, dynamic>>[];
    final originalIds = <String>{};

    for (final item in rawRecords) {
      if (item is! Map) {
        throw Exception('Invalid record in backup.');
      }

      final id = item['id'];
      final type = item['type'];
      final rawData = item['data'];

      if (id is! String ||
          id.trim().isEmpty ||
          rawData is! Map) {
        throw Exception('Invalid record information.');
      }

      if (!originalIds.add(id)) {
        throw Exception('Duplicate record ID in backup: $id');
      }

      final recordType = type is String && type.trim().isNotEmpty
          ? type.trim()
          : rawData['type']?.toString() ?? '';

      if (recordType.isEmpty) {
        throw Exception('Record type is missing.');
      }

      if (_isExcludedRecord(id, recordType)) {
        continue;
      }

      final decodedData = _decodeValue(rawData);

      if (decodedData is! Map) {
        throw Exception('Invalid record data for $id.');
      }

      final recordData = Map<String, dynamic>.from(decodedData);

      recordData['type'] = recordType;

      // Keep the original IDs and update portable references.
      final rewrittenData = _rewriteReferences(
        recordData,
        idMapping: {
          for (final recordId in originalIds) recordId: recordId,
        },
        currentUid: currentUid,
      );

      if (rewrittenData is! Map) {
        throw Exception('Could not prepare record $id.');
      }

      final cleanData = _removeUnavailableLocalImages(
        Map<String, dynamic>.from(rewrittenData),
      );

      cleanData['type'] = recordType;

      recordsToRestore.add({
        'id': id,
        'type': recordType,
        'data': cleanData,
      });
    }
    // 2. Pause normal synchronization.
    await SyncService.instance.pauseForBackupRestore();

    bool resumed = false;
    bool restoreCompleted = false;

    try {
      // Delete old project records from Firebase.
      // The users/{uid} account document remains untouched.
      await _deleteCloudProjectRecords(currentUid);

      // Replace local project records.
      // user_profiles and profile_update operations are preserved.
      final restoredCount = await _localDatabase.replaceAllRecords(
        uid: currentUid,
        records: recordsToRestore,
      );

      // Allow the restored records to sync.
      await SyncService.instance.resumeAfterBackupRestore(
        syncImmediately: false,
      );

      resumed = true;

      // Upload all restored records and wait for Firebase confirmation.
      await SyncService.instance.syncPendingOperationsAndWait();

      restoreCompleted = true;

      return restoredCount;
    } finally {
      if (!resumed) {
        await SyncService.instance.resumeAfterBackupRestore(
          syncImmediately: false,
        );
      } else if (!restoreCompleted) {
        // If upload failed, allow pending operations to retry.
        await SyncService.instance.resumeAfterBackupRestore();
      }
    }
  }

  static Future<void> _deleteCloudProjectRecords(String uid) async {
    final snapshot = await _collection(uid).get();

    final documentsToDelete =
    <DocumentReference<Map<String, dynamic>>>[];

    for (final document in snapshot.docs) {
      final data = document.data();

      final type = data['type']?.toString() ?? '';

      if (_isExcludedRecord(document.id, type)) {
        continue;
      }

      documentsToDelete.add(document.reference);
    }

    const batchSize = 400;

    for (int i = 0; i < documentsToDelete.length; i += batchSize) {
      final batch = _firestore.batch();

      final end = (i + batchSize < documentsToDelete.length)
          ? i + batchSize
          : documentsToDelete.length;

      for (int j = i; j < end; j++) {
        batch.delete(documentsToDelete[j]);
      }

      await batch.commit();
    }
  }

  static String? _findExistingOtherGroupId(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> cloudDocs,
    List<Map<String, dynamic>> localRecords,
  ) {
    for (final document in cloudDocs) {
      final data = document.data();

      if (data['type'] == 'group' && _isOtherGroup(document.id, data)) {
        return document.id;
      }
    }

    for (final record in localRecords) {
      final rawData = record['data'];

      if (rawData is! Map) continue;

      final data = Map<String, dynamic>.from(rawData);
      final id = record['id']?.toString() ?? '';
      final type = record['type']?.toString() ?? data['type']?.toString() ?? '';

      if (type == 'group' && _isOtherGroup(id, data)) {
        return id;
      }
    }

    return null;
  }

  static bool _isOtherGroup(String id, Map<String, dynamic> data) {
    final normalizedId = id.trim().toLowerCase();
    final title = data['groupTitle']?.toString().trim().toLowerCase();

    return normalizedId == 'system_other_group' ||
        normalizedId == '__other__' ||
        title == 'other' ||
        title == 'أخرى' ||
        title == 'اخرى';
  }

  static dynamic _encodeValue(dynamic value) {
    if (value is Timestamp) {
      return {
        '__backup_type': 'timestamp',
        'value': value.toDate().toUtc().toIso8601String(),
      };
    }

    if (value is GeoPoint) {
      return {
        '__backup_type': 'geopoint',
        'latitude': value.latitude,
        'longitude': value.longitude,
      };
    }

    if (value is DocumentReference) {
      return {'__backup_type': 'document_reference', 'path': value.path};
    }

    if (value is DateTime) {
      return {
        '__backup_type': 'datetime',
        'value': value.toUtc().toIso8601String(),
      };
    }

    if (value is Uint8List) {
      return {'__backup_type': 'bytes', 'value': base64Encode(value)};
    }

    if (value is Map) {
      final result = <String, dynamic>{};

      value.forEach((key, item) {
        result[key.toString()] = _encodeValue(item);
      });

      return result;
    }

    if (value is List) {
      return value.map(_encodeValue).toList();
    }

    return value;
  }

  static dynamic _decodeValue(dynamic value) {
    if (value is List) {
      return value.map(_decodeValue).toList();
    }

    if (value is Map) {
      final type = value['__backup_type'];

      if (type == 'timestamp') {
        return Timestamp.fromDate(DateTime.parse(value['value'] as String));
      }

      if (type == 'geopoint') {
        return GeoPoint(
          (value['latitude'] as num).toDouble(),
          (value['longitude'] as num).toDouble(),
        );
      }

      if (type == 'document_reference') {
        // نحتفظ بالمسار حتى ننتهي من تخصيص IDs الجديدة.
        return {
          '__portable_reference': true,
          'path': value['path']?.toString() ?? '',
        };
      }

      if (type == 'datetime') {
        return DateTime.parse(value['value'] as String);
      }

      if (type == 'bytes') {
        return base64Decode(value['value'] as String);
      }

      final result = <String, dynamic>{};

      value.forEach((key, item) {
        result[key.toString()] = _decodeValue(item);
      });

      return result;
    }

    return value;
  }

  static dynamic _rewriteReferences(
    dynamic value, {
    required Map<String, String> idMapping,
    required String currentUid,
  }) {
    if (value is List) {
      return value
          .map(
            (item) => _rewriteReferences(
              item,
              idMapping: idMapping,
              currentUid: currentUid,
            ),
          )
          .toList();
    }

    if (value is Map) {
      final map = Map<String, dynamic>.from(value);

      if (map['__portable_reference'] == true) {
        final originalPath = map['path']?.toString() ?? '';
        final segments = originalPath.split('/');

        if (segments.length == 4 &&
            segments[0] == 'users' &&
            segments[2] == 'taqseet') {
          final oldId = segments[3];
          final newId = idMapping[oldId];

          if (newId != null) {
            return {
              '__portable_reference': true,
              'path': 'users/$currentUid/taqseet/$newId',
            };
          }

          // المرجع يشير إلى سجل لم يتم استيراده.
          return {'__portable_reference': true, 'path': ''};
        }

        return {'__portable_reference': true, 'path': ''};
      }

      final result = <String, dynamic>{};

      map.forEach((key, item) {
        result[key] = _rewriteReferences(
          item,
          idMapping: idMapping,
          currentUid: currentUid,
        );
      });

      return result;
    }

    return value;
  }

  static Map<String, dynamic> _removeUnavailableLocalImages(
    Map<String, dynamic> data,
  ) {
    final result = <String, dynamic>{};

    for (final entry in data.entries) {
      final key = entry.key;
      final normalizedKey = key.toLowerCase();
      final value = entry.value;

      if (normalizedKey.contains('localimagepath') ||
          normalizedKey.contains('localphotopath')) {
        continue;
      }

      if (value is Map) {
        result[key] = _removeUnavailableLocalImages(
          Map<String, dynamic>.from(value),
        );
        continue;
      }

      if (value is List) {
        result[key] = value.map((item) {
          if (item is Map) {
            return _removeUnavailableLocalImages(
              Map<String, dynamic>.from(item),
            );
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

  static bool _isLocalPath(String value) {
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

    return value.contains('/') || value.contains(r'\');
  }
}

class _BackupRecord {
  final String originalId;
  final String type;
  final Map<String, dynamic> data;

  const _BackupRecord({
    required this.originalId,
    required this.type,
    required this.data,
  });
}
