import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class BackupDataService {
  BackupDataService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const int _formatVersion = 1;
  static const int _batchLimit = 400;

  static const List<String> _profileFields = [
    'name',
    'phoneNumber',
    'jobTitle',
    'birthday',
    'gender',
    'image',
  ];

  static String get _currentUid {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No authenticated user found.');
    }

    return user.uid;
  }

  static DocumentReference<Map<String, dynamic>> get _userReference {
    return _firestore.collection('users').doc(_currentUid);
  }

  static CollectionReference<Map<String, dynamic>> get _taqseetCollection {
    return _userReference.collection('taqseet');
  }

  static Future<String> createBackupJson() async {
    final uid = _currentUid;

    final userDocument = await _userReference.get();

    if (!userDocument.exists || userDocument.data() == null) {
      throw Exception('User profile was not found.');
    }

    final recordsSnapshot = await _taqseetCollection.get();

    final userData = userDocument.data()!;

    final profileData = <String, dynamic>{};

    for (final field in _profileFields) {
      if (userData.containsKey(field)) {
        profileData[field] = userData[field];
      }
    }

    final records = <Map<String, dynamic>>[];

    for (final document in recordsSnapshot.docs) {
      records.add({'id': document.id, 'data': _encodeValue(document.data())});
    }

    final backup = <String, dynamic>{
      'formatVersion': _formatVersion,
      'uid': uid,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'profile': _encodeValue(profileData),
      'records': records,
    };

    return jsonEncode(backup);
  }

  static Future<void> restoreBackupJson(String jsonString) async {
    final uid = _currentUid;

    final decoded = jsonDecode(jsonString);

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid backup file.');
    }

    if (decoded['formatVersion'] != _formatVersion) {
      throw Exception('Unsupported backup file version.');
    }

    if (decoded['uid'] != uid) {
      throw Exception('This backup belongs to another account.');
    }

    final rawProfile = decoded['profile'];
    final rawRecords = decoded['records'];

    if (rawProfile is! Map || rawRecords is! List) {
      throw Exception('Backup data is incomplete.');
    }

    final decodedProfile = _decodeValue(rawProfile);

    if (decodedProfile is! Map) {
      throw Exception('Invalid profile data.');
    }

    final profileData = <String, dynamic>{};

    for (final field in _profileFields) {
      if (decodedProfile.containsKey(field)) {
        profileData[field] = decodedProfile[field];
      }
    }

    final restoredRecords = <String, Map<String, dynamic>>{};

    for (final item in rawRecords) {
      if (item is! Map) {
        throw Exception('Invalid record in backup.');
      }

      final id = item['id'];
      final rawData = item['data'];

      if (id is! String || id.trim().isEmpty || rawData is! Map) {
        throw Exception('Invalid record information.');
      }

      if (restoredRecords.containsKey(id)) {
        throw Exception('Duplicate record ID in backup.');
      }

      final decodedData = _decodeValue(rawData);

      if (decodedData is! Map) {
        throw Exception('Invalid record data.');
      }

      restoredRecords[id] = Map<String, dynamic>.from(decodedData);
    }

    // Read current records before changing Firestore.
    final currentRecords = await _taqseetCollection.get();

    final recordIds = restoredRecords.keys.toSet();
    final recordEntries = restoredRecords.entries.toList();

    // Restore records in batches.
    for (int start = 0; start < recordEntries.length; start += _batchLimit) {
      final end = (start + _batchLimit < recordEntries.length)
          ? start + _batchLimit
          : recordEntries.length;

      final batch = _firestore.batch();

      for (int i = start; i < end; i++) {
        final entry = recordEntries[i];

        final document = _taqseetCollection.doc(entry.key);

        batch.set(document, entry.value);
      }

      await batch.commit();
    }

    // Delete records that are not included in the backup.
    final recordsToDelete = currentRecords.docs
        .where((document) => !recordIds.contains(document.id))
        .toList();

    for (int start = 0; start < recordsToDelete.length; start += _batchLimit) {
      final end = (start + _batchLimit < recordsToDelete.length)
          ? start + _batchLimit
          : recordsToDelete.length;

      final batch = _firestore.batch();

      for (int i = start; i < end; i++) {
        batch.delete(recordsToDelete[i].reference);
      }

      await batch.commit();
    }

    // Update allowed profile fields only.
    // Email, role, biometric settings and credentials remain unchanged.
    if (profileData.isNotEmpty) {
      await _userReference.set(profileData, SetOptions(merge: true));
    }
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
        return _firestore.doc(value['path'] as String);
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
}
