import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart' hide Transaction;
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

class LocalDatabaseService {
  LocalDatabaseService._();

  static final LocalDatabaseService instance = LocalDatabaseService._();
  Database? _database;
  final Map<String, StreamController<List<Map<String, dynamic>>>> _controllers =
      {};
  static const int defaultPageSize = 20;
  final Map<String, StreamController<Map<String, dynamic>?>>
  _projectStateControllers = {};

  Future<void> initialize() async {
    if (_database != null) return;
    final databasePath = await getDatabasesPath();
    final dbPath = path.join(databasePath, 'smart_installment.db');
    _database = await openDatabase(
      dbPath,
      version: 6,
      onCreate: (db, version) async {
        await db.execute('''
    CREATE TABLE records (
      uid TEXT NOT NULL,
      id TEXT NOT NULL,
      type TEXT NOT NULL,
      data TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      revision INTEGER NOT NULL DEFAULT 1,
      is_deleted INTEGER NOT NULL DEFAULT 0,
      sync_status TEXT NOT NULL DEFAULT 'pending',
      PRIMARY KEY (uid, id)
    )
  ''');
        await db.execute('''
    CREATE TABLE sync_queue (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      uid TEXT NOT NULL,
      record_id TEXT NOT NULL,
      type TEXT NOT NULL,
      operation TEXT NOT NULL,
      payload TEXT,
      revision INTEGER NOT NULL,
      created_at TEXT NOT NULL,
      retry_count INTEGER NOT NULL DEFAULT 0,
      last_error TEXT
    )
  ''');
        await db.execute('''
    CREATE INDEX records_uid_type_index
    ON records (uid, type)
  ''');
        await db.execute('''
    CREATE INDEX records_pagination_index
    ON records (uid, type, is_deleted, updated_at DESC)
  ''');
        await db.execute('''
    CREATE INDEX sync_queue_uid_index
    ON sync_queue (uid, id)
  ''');
        await db.execute('''
    CREATE TABLE user_profiles (
      uid TEXT PRIMARY KEY,
      data TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
        await db.execute('''
    CREATE TABLE project_state (
      uid TEXT PRIMARY KEY,
      project_id TEXT NOT NULL,
      started_at TEXT NOT NULL,
      profit_baseline REAL NOT NULL DEFAULT 0,
      opening_cash REAL NOT NULL DEFAULT 0,
      opening_collected REAL NOT NULL DEFAULT 0,
      opening_purchase_prices REAL NOT NULL DEFAULT 0,
      opening_main_capital REAL NOT NULL DEFAULT 0,
      updated_at TEXT NOT NULL
    )
  ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
          CREATE TABLE user_profiles (
            uid TEXT PRIMARY KEY,
            data TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        }
        if (oldVersion < 3) {
          await db.execute('''
          CREATE INDEX IF NOT EXISTS records_pagination_index
          ON records (uid, type, is_deleted, updated_at DESC)
        ''');
        }
        if (oldVersion < 4) {
          await db.execute('''
          CREATE TABLE IF NOT EXISTS project_state (
            uid TEXT PRIMARY KEY,
            project_id TEXT NOT NULL,
            started_at TEXT NOT NULL,
            profit_baseline REAL NOT NULL DEFAULT 0,
            updated_at TEXT NOT NULL
          )
        ''');
        }
        if (oldVersion < 5) {
          final columns = await db.rawQuery('PRAGMA table_info(project_state)');
          final existingColumns = columns
              .map((column) => column['name'].toString())
              .toSet();
          if (!existingColumns.contains('opening_cash')) {
            await db.execute('''
            ALTER TABLE project_state
            ADD COLUMN opening_cash REAL NOT NULL DEFAULT 0
          ''');
          }
          if (!existingColumns.contains('opening_collected')) {
            await db.execute('''
            ALTER TABLE project_state
            ADD COLUMN opening_collected REAL NOT NULL DEFAULT 0
          ''');
          }
          if (!existingColumns.contains('opening_purchase_prices')) {
            await db.execute('''
            ALTER TABLE project_state
            ADD COLUMN opening_purchase_prices REAL NOT NULL DEFAULT 0
          ''');
          }
          final projectRows = await db.query('project_state', columns: ['uid']);
          for (final projectRow in projectRows) {
            final uid = projectRow['uid'].toString();
            final partnerRows = await db.query(
              'records',
              where: 'uid = ? AND type = ? AND is_deleted = 0',
              whereArgs: [uid, 'partner'],
            );
            double mainCapital = 0;
            for (final partnerRow in partnerRows) {
              final data = _decodeMap(partnerRow['data'] as String);
              mainCapital += _toDouble(data['mainCapital']);
            }
            await db.update(
              'project_state',
              {
                'opening_cash': mainCapital,
                'opening_collected': 0.0,
                'opening_purchase_prices': 0.0,
              },
              where: 'uid = ?',
              whereArgs: [uid],
            );
          }
        }
        if (oldVersion < 6) {
          final columns = await db.rawQuery('PRAGMA table_info(project_state)');
          final existingColumns = columns
              .map((column) => column['name'].toString())
              .toSet();
          if (!existingColumns.contains('opening_main_capital')) {
            await db.execute('''
      ALTER TABLE project_state
      ADD COLUMN opening_main_capital REAL NOT NULL DEFAULT 0
    ''');
          }
          final projectRows = await db.query('project_state');
          for (final projectRow in projectRows) {
            final uid = projectRow['uid'].toString();
            final partnerRows = await db.query(
              'records',
              where: 'uid = ? AND type = ? AND is_deleted = 0',
              whereArgs: [uid, 'partner'],
            );
            double currentMainCapital = 0;
            for (final partnerRow in partnerRows) {
              final data = _decodeMap(partnerRow['data'] as String);

              currentMainCapital += _toDouble(data['mainCapital']);
            }
            await db.update(
              'project_state',
              {'opening_main_capital': currentMainCapital},
              where: 'uid = ?',
              whereArgs: [uid],
            );
          }
        }
      },
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );
  }

  Database get _db {
    final database = _database;
    if (database == null) {
      throw StateError(
        'LocalDatabaseService.initialize() must be called first.',
      );
    }
    return database;
  }

  String _generateId() {
    const characters =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    return List.generate(
      20,
      (_) => characters[random.nextInt(characters.length)],
    ).join();
  }

  String _streamKey(String uid, String type) => '${uid}_$type';

  Map<String, dynamic> _encodeMap(Map<String, dynamic> data) {
    return data.map((key, value) => MapEntry(key, _encodeValue(value)));
  }

  dynamic _encodeValue(dynamic value) {
    if (value is Timestamp) {
      return {
        '__local_type': 'timestamp',
        'value': value.toDate().toIso8601String(),
      };
    }
    if (value is DateTime) {
      return {'__local_type': 'datetime', 'value': value.toIso8601String()};
    }
    if (value is GeoPoint) {
      return {
        '__local_type': 'geopoint',
        'latitude': value.latitude,
        'longitude': value.longitude,
      };
    }
    if (value is Map) {
      return value.map(
        (key, item) => MapEntry(key.toString(), _encodeValue(item)),
      );
    }
    if (value is List) {
      return value.map(_encodeValue).toList();
    }
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }
    return value.toString();
  }

  dynamic _decodeValue(dynamic value) {
    if (value is Map) {
      final map = Map<String, dynamic>.from(value);
      final localType = map['__local_type'];
      if (localType == 'timestamp') {
        return Timestamp.fromDate(DateTime.parse(map['value'] as String));
      }
      if (localType == 'datetime') {
        return DateTime.parse(map['value'] as String);
      }
      if (localType == 'geopoint') {
        return GeoPoint(
          (map['latitude'] as num).toDouble(),
          (map['longitude'] as num).toDouble(),
        );
      }
      return map.map((key, item) => MapEntry(key, _decodeValue(item)));
    }
    if (value is List) {
      return value.map(_decodeValue).toList();
    }
    return value;
  }

  Map<String, dynamic> _decodeMap(String json) {
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    return Map<String, dynamic>.from(_decodeValue(decoded) as Map);
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  bool _deepEquals(dynamic first, dynamic second) {
    if (first == null && second == null) return true;
    if (first == null || second == null) return false;
    if (first is Timestamp) {
      first = first.toDate();
    }
    if (second is Timestamp) {
      second = second.toDate();
    }
    if (first is DateTime && second is DateTime) {
      return first.isAtSameMomentAs(second);
    }
    if (first is num && second is num) {
      return (first.toDouble() - second.toDouble()).abs() < 0.000001;
    }
    if (first is GeoPoint && second is GeoPoint) {
      return first.latitude == second.latitude &&
          first.longitude == second.longitude;
    }
    if (first is Map && second is Map) {
      if (first.length != second.length) return false;
      for (final entry in first.entries) {
        final key = entry.key.toString();
        if (!second.containsKey(key)) {
          return false;
        }
        if (!_deepEquals(entry.value, second[key])) {
          return false;
        }
      }
      return true;
    }
    if (first is List && second is List) {
      if (first.length != second.length) return false;
      for (int i = 0; i < first.length; i++) {
        if (!_deepEquals(first[i], second[i])) {
          return false;
        }
      }
      return true;
    }
    return first == second;
  }

  bool _partnerBaseDataMatches({
    required Map<String, dynamic> archivedData,
    required Map<String, dynamic> currentData,
  }) {
    const calculatedFields = {
      'partnersPercentage',
      'partnerNetProfit',
      'partnerNewCapital',
      'createdAt',
      'updatedAt',
    };
    final keys = <String>{...archivedData.keys, ...currentData.keys};
    for (final key in keys) {
      if (calculatedFields.contains(key)) continue;
      if (!_deepEquals(archivedData[key], currentData[key])) {
        return false;
      }
    }
    return true;
  }

  void _debugPartnerDifferences({
    required String partnerId,
    required Map<String, dynamic> expectedData,
    required Map<String, dynamic> currentData,
  }) {
    const ignoredFields = {
      'partnersPercentage',
      'partnerNetProfit',
      'partnerNewCapital',
      'createdAt',
      'updatedAt',
    };
    final keys = <String>{...expectedData.keys, ...currentData.keys};
    print('========== PARTNER UNDO DIFFERENCES ==========');
    print('Partner ID: $partnerId');
    bool hasDifference = false;
    for (final key in keys) {
      if (ignoredFields.contains(key)) continue;
      final expectedValue = expectedData[key];
      final currentValue = currentData[key];
      if (!_deepEquals(expectedValue, currentValue)) {
        hasDifference = true;
        print('Field: $key');
        print('Expected: $expectedValue');
        print('Current: $currentValue');
        print('Expected type: ${expectedValue.runtimeType}');
        print('Current type: ${currentValue.runtimeType}');
        print('---------------------------------------------');
      }
    }
    if (!hasDifference) {
      print('No differences found.');
    }
    print('==============================================');
  }

  void _debugSummaryDifferences({
    required Map<String, dynamic> expectedData,
    required Map<String, dynamic> currentData,
  }) {
    const ignoredFields = {'updatedAt', 'secondaryProfitTotal'};
    final keys = <String>{...expectedData.keys, ...currentData.keys};
    print('========== SUMMARY UNDO DIFFERENCES ==========');
    bool hasDifference = false;
    for (final key in keys) {
      if (ignoredFields.contains(key)) {
        continue;
      }
      if (key == 'adminProfitMargin' &&
          !expectedData.containsKey(key) &&
          _deepEquals(currentData[key], 100.0)) {
        continue;
      }
      final expectedValue = expectedData[key];
      final currentValue = currentData[key];
      if (!_deepEquals(expectedValue, currentValue)) {
        hasDifference = true;
        print('Field: $key');
        print('Expected: $expectedValue');
        print('Current: $currentValue');
        print('Expected type: ${expectedValue.runtimeType}');
        print('Current type: ${currentValue.runtimeType}');
        print('---------------------------------------------');
      }
    }
    if (!hasDifference) {
      print('No differences found.');
    }
    print('==============================================');
  }

  bool _summaryBaseDataMatches({
    required Map<String, dynamic> expectedData,
    required Map<String, dynamic> currentData,
  }) {
    const ignoredFields = {'updatedAt', 'secondaryProfitTotal'};
    for (final entry in expectedData.entries) {
      final key = entry.key;
      if (ignoredFields.contains(key)) {
        continue;
      }
      if (!_deepEquals(entry.value, currentData[key])) {
        return false;
      }
    }
    // PartnerCubit may add this default field after project creation.
    if (!expectedData.containsKey('adminProfitMargin') &&
        currentData.containsKey('adminProfitMargin')) {
      if (!_deepEquals(currentData['adminProfitMargin'], 100.0)) {
        return false;
      }
    }
    // Reject unexpected fields except known calculated/default fields.
    for (final key in currentData.keys) {
      if (ignoredFields.contains(key)) {
        continue;
      }
      if (!expectedData.containsKey(key) && key != 'adminProfitMargin') {
        return false;
      }
    }
    return true;
  }

  Future<int> _saveRecordInTransaction({
    required Transaction transaction,
    required String uid,
    required String id,
    required String type,
    required Map<String, dynamic> data,
    required DateTime now,
  }) async {
    final existing = await transaction.query(
      'records',
      columns: ['revision', 'data'],
      where: 'uid = ? AND id = ?',
      whereArgs: [uid, id],
      limit: 1,
    );
    final previousRevision = existing.isEmpty
        ? 0
        : (existing.first['revision'] as int? ?? 0);
    final revision = previousRevision + 1;
    final recordData = Map<String, dynamic>.from(data);
    recordData['type'] = type;
    recordData['updatedAt'] = now;
    if (existing.isEmpty && !recordData.containsKey('createdAt')) {
      recordData['createdAt'] = now;
    }
    final encodedData = jsonEncode(_encodeMap(recordData));
    await transaction.delete(
      'sync_queue',
      where: 'uid = ? AND record_id = ?',
      whereArgs: [uid, id],
    );
    await transaction.insert('records', {
      'uid': uid,
      'id': id,
      'type': type,
      'data': encodedData,
      'updated_at': now.toIso8601String(),
      'revision': revision,
      'is_deleted': 0,
      'sync_status': 'pending',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await transaction.insert('sync_queue', {
      'uid': uid,
      'record_id': id,
      'type': type,
      'operation': 'save',
      'payload': encodedData,
      'revision': revision,
      'created_at': now.toIso8601String(),
    });
    return revision;
  }

  Future<int> _deleteRecordInTransaction({
    required Transaction transaction,
    required String uid,
    required String id,
    required String type,
    required DateTime now,
  }) async {
    final existing = await transaction.query(
      'records',
      columns: ['revision', 'data'],
      where: 'uid = ? AND id = ?',
      whereArgs: [uid, id],
      limit: 1,
    );
    if (existing.isEmpty) return 0;
    final revision = (existing.first['revision'] as int) + 1;
    final payload = existing.first['data'] as String;
    await transaction.delete(
      'sync_queue',
      where: 'uid = ? AND record_id = ?',
      whereArgs: [uid, id],
    );
    await transaction.update(
      'records',
      {
        'revision': revision,
        'updated_at': now.toIso8601String(),
        'is_deleted': 1,
        'sync_status': 'pending',
      },
      where: 'uid = ? AND id = ?',
      whereArgs: [uid, id],
    );
    await transaction.insert('sync_queue', {
      'uid': uid,
      'record_id': id,
      'type': type,
      'operation': 'delete',
      'payload': payload,
      'revision': revision,
      'created_at': now.toIso8601String(),
    });
    return revision;
  }

  Future<String> saveRecord({
    required String uid,
    required String type,
    required Map<String, dynamic> data,
    String? documentId,
  }) async {
    final id = documentId ?? _generateId();
    final now = DateTime.now();
    await _db.transaction((transaction) async {
      final existing = await transaction.query(
        'records',
        columns: ['revision', 'data'],
        where: 'uid = ? AND id = ?',
        whereArgs: [uid, id],
        limit: 1,
      );
      final previousRevision = existing.isEmpty
          ? 0
          : (existing.first['revision'] as int? ?? 0);
      final revision = previousRevision + 1;
      final recordData = Map<String, dynamic>.from(data);
      recordData['type'] = type;
      recordData['updatedAt'] = now;
      if (existing.isEmpty && !recordData.containsKey('createdAt')) {
        recordData['createdAt'] = now;
      }
      final encodedData = jsonEncode(_encodeMap(recordData));
      await transaction.insert('records', {
        'uid': uid,
        'id': id,
        'type': type,
        'data': encodedData,
        'updated_at': now.toIso8601String(),
        'revision': revision,
        'is_deleted': 0,
        'sync_status': 'pending',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await transaction.insert('sync_queue', {
        'uid': uid,
        'record_id': id,
        'type': type,
        'operation': 'save',
        'payload': encodedData,
        'revision': revision,
        'created_at': now.toIso8601String(),
      });
    });
    await _notifyChanges(uid, type);
    return id;
  }

  Future<void> deleteRecord({
    required String uid,
    required String documentId,
    required String type,
  }) async {
    final now = DateTime.now();
    await _db.transaction((transaction) async {
      await _deleteRecordInTransaction(
        transaction: transaction,
        uid: uid,
        id: documentId,
        type: type,
        now: now,
      );
    });
    await _notifyChanges(uid, type);
  }

  Future<void> deleteProjectArchives({
    required String uid,
    required List<String> archiveIds,
  }) async {
    if (archiveIds.isEmpty) return;
    final now = DateTime.now();
    await _db.transaction((transaction) async {
      for (final archiveId in archiveIds) {
        if (archiveId.isEmpty) continue;
        final rows = await transaction.query(
          'records',
          columns: ['id'],
          where: '''
          uid = ?
          AND id = ?
          AND type = ?
          AND is_deleted = 0
        ''',
          whereArgs: [uid, archiveId, 'project_archive'],
          limit: 1,
        );
        if (rows.isEmpty) continue;
        await _deleteRecordInTransaction(
          transaction: transaction,
          uid: uid,
          id: archiveId,
          type: 'project_archive',
          now: now,
        );
      }
    });
    await _notifyChanges(uid, 'project_archive');
  }

  Future<Map<String, dynamic>?> getRecord({
    required String uid,
    required String documentId,
  }) async {
    final result = await _db.query(
      'records',
      where: 'uid = ? AND id = ? AND is_deleted = 0',
      whereArgs: [uid, documentId],
      limit: 1,
    );
    if (result.isEmpty) return null;
    return _decodeMap(result.first['data'] as String);
  }

  Future<List<Map<String, dynamic>>> getRecordsPage({
    required String uid,
    required String type,
    int limit = defaultPageSize,
    int offset = 0,
  }) async {
    final safeLimit = limit < 1 ? defaultPageSize : limit;
    final safeOffset = offset < 0 ? 0 : offset;
    final result = await _db.query(
      'records',
      where: 'uid = ? AND type = ? AND is_deleted = 0',
      whereArgs: [uid, type],
    );
    final records = <Map<String, dynamic>>[];
    for (final row in result) {
      final data = _decodeMap(row['data'] as String);
      data['id'] = row['id'];
      records.add(data);
    }
    if (type == 'customer') {
      records.sort((a, b) {
        final nameA = a['customerName']?.toString() ?? '';
        final nameB = b['customerName']?.toString() ?? '';
        final comparison = _compareArabicEnglishNames(nameA, nameB);
        if (comparison != 0) return comparison;
        return (a['id']?.toString() ?? '').compareTo(b['id']?.toString() ?? '');
      });
    } else {
      records.sort((a, b) {
        return (a['id']?.toString() ?? '').compareTo(b['id']?.toString() ?? '');
      });
    }
    if (safeOffset >= records.length) {
      return [];
    }
    final endIndex = (safeOffset + safeLimit > records.length)
        ? records.length
        : safeOffset + safeLimit;
    return records.sublist(safeOffset, endIndex);
  }

  String _normalizeCustomerName(String value) {
    String normalized = value.trim().toLowerCase();
    normalized = normalized
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll('\u0640', '')
        .replaceAll(RegExp(r'\s+'), ' ');
    normalized = normalized
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي');
    return normalized;
  }

  int _getCustomerCharacterRank(int character) {
    if (character == 32) return 0;
    if (character >= 48 && character <= 57) {
      return 10 + character - 48;
    }
    const arabicLetters = 'ابتثجحخدذرزسشصضطظعغفقكلمنهوي';
    final arabicIndex = arabicLetters.indexOf(String.fromCharCode(character));
    if (arabicIndex != -1) {
      return 30 + arabicIndex;
    }
    if (character >= 97 && character <= 122) {
      return 100 + character - 97;
    }
    return 200 + character;
  }

  int _compareArabicEnglishNames(String first, String second) {
    final firstName = _normalizeCustomerName(first);
    final secondName = _normalizeCustomerName(second);
    final firstCharacters = firstName.runes.toList();
    final secondCharacters = secondName.runes.toList();
    final minimumLength = firstCharacters.length < secondCharacters.length
        ? firstCharacters.length
        : secondCharacters.length;
    for (int i = 0; i < minimumLength; i++) {
      final firstRank = _getCustomerCharacterRank(firstCharacters[i]);
      final secondRank = _getCustomerCharacterRank(secondCharacters[i]);
      if (firstRank != secondRank) {
        return firstRank.compareTo(secondRank);
      }
    }
    return firstCharacters.length.compareTo(secondCharacters.length);
  }

  Future<int> getRecordsCount({
    required String uid,
    required String type,
  }) async {
    final result = await _db.rawQuery(
      '''
      SELECT COUNT(*) AS count
      FROM records
      WHERE uid = ? AND type = ? AND is_deleted = 0
      ''',
      [uid, type],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<List<Map<String, dynamic>>> getRecords({
    required String uid,
    required String type,
  }) async {
    final result = await _db.query(
      'records',
      where: 'uid = ? AND type = ? AND is_deleted = 0',
      whereArgs: [uid, type],
      orderBy: 'updated_at DESC',
    );
    return result.map((row) {
      final data = _decodeMap(row['data'] as String);
      data['id'] = row['id'];
      return data;
    }).toList();
  }

  Stream<List<Map<String, dynamic>>> watchRecords({
    required String uid,
    required String type,
  }) {
    final key = _streamKey(uid, type);
    final controller = _controllers.putIfAbsent(
      key,
      () => StreamController<List<Map<String, dynamic>>>.broadcast(),
    );
    return Stream<List<Map<String, dynamic>>>.multi((multiController) {
      bool initialLoaded = false;
      final pendingEvents = <List<Map<String, dynamic>>>[];
      final subscription = controller.stream.listen(
        (records) {
          if (initialLoaded) {
            multiController.add(records);
          } else {
            pendingEvents.add(records);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          multiController.addError(error, stackTrace);
        },
      );
      unawaited(() async {
        try {
          final initialRecords = await getRecords(uid: uid, type: type);
          multiController.add(initialRecords);
          while (pendingEvents.isNotEmpty) {
            pendingEvents.clear();
            final latestRecords = await getRecords(uid: uid, type: type);
            multiController.add(latestRecords);
          }
          initialLoaded = true;
        } catch (error, stackTrace) {
          multiController.addError(error, stackTrace);
        }
      }());
      multiController.onCancel = () {
        return subscription.cancel();
      };
    });
  }

  Map<String, dynamic> _projectStateSqlRowFromData({
    required String uid,
    required Map<String, dynamic> data,
  }) {
    return {
      'uid': uid,
      'project_id': data['projectId']?.toString() ?? '',
      'started_at': _dateValueToSql(data['startedAt']),
      'profit_baseline': _toDouble(data['profitBaseline']),
      'opening_cash': _toDouble(data['openingCash']),
      'opening_collected': _toDouble(data['openingCollected']),
      'opening_purchase_prices': _toDouble(data['openingPurchasePrices']),
      'opening_main_capital': _toDouble(data['openingMainCapital']),
      'updated_at': _dateValueToSql(data['updatedAt']),
    };
  }

  Map<String, dynamic> _projectStateDataFromSqlRow(Map<String, dynamic> row) {
    return {
      'projectId': row['project_id'],
      'startedAt': DateTime.parse(row['started_at'].toString()),
      'profitBaseline': _toDouble(row['profit_baseline']),
      'openingCash': _toDouble(row['opening_cash']),
      'openingCollected': _toDouble(row['opening_collected']),
      'openingPurchasePrices': _toDouble(row['opening_purchase_prices']),
      'openingMainCapital': _toDouble(row['opening_main_capital']),
      'updatedAt': DateTime.parse(row['updated_at'].toString()),
    };
  }

  String _projectStateStreamKey(String uid) => 'project_state_$uid';

  Stream<Map<String, dynamic>?> watchProjectState({required String uid}) {
    final key = _projectStateStreamKey(uid);
    final controller = _projectStateControllers.putIfAbsent(
      key,
      () => StreamController<Map<String, dynamic>?>.broadcast(),
    );
    return Stream<Map<String, dynamic>?>.multi((multiController) {
      bool initialLoaded = false;
      final pendingEvents = <Map<String, dynamic>?>[];
      final subscription = controller.stream.listen(
        (state) {
          if (initialLoaded) {
            multiController.add(state);
          } else {
            pendingEvents.add(state);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          multiController.addError(error, stackTrace);
        },
      );
      unawaited(() async {
        try {
          final initialState = await getProjectState(uid: uid);
          multiController.add(initialState);
          while (pendingEvents.isNotEmpty) {
            final events = List<Map<String, dynamic>?>.from(pendingEvents);
            pendingEvents.clear();
            for (final event in events) {
              multiController.add(event);
            }
          }
          initialLoaded = true;
        } catch (error, stackTrace) {
          multiController.addError(error, stackTrace);
        }
      }());
      multiController.onCancel = () {
        return subscription.cancel();
      };
    });
  }

  Future<void> _notifyProjectStateChanged(String uid) async {
    final key = _projectStateStreamKey(uid);
    final controller = _projectStateControllers[key];
    if (controller == null || controller.isClosed) return;
    final state = await getProjectState(uid: uid);
    if (!controller.isClosed) {
      controller.add(state);
    }
  }

  Future<void> _notifyChanges(String uid, String type) async {
    final key = _streamKey(uid, type);
    final controller = _controllers[key];
    if (controller == null || controller.isClosed) return;
    final records = await getRecords(uid: uid, type: type);
    controller.add(records);
  }

  Future<List<Map<String, dynamic>>> getPendingOperations({
    required String uid,
  }) async {
    final result = await _db.query(
      'sync_queue',
      where: 'uid = ?',
      whereArgs: [uid],
      orderBy: 'id ASC',
    );
    return result.map((row) {
      final operation = Map<String, dynamic>.from(row);
      final payload = operation['payload'];
      operation['payload'] = payload == null
          ? null
          : _decodeMap(payload as String);
      return operation;
    }).toList();
  }

  Future<void> markOperationSynced({required int queueId}) async {
    await _db.transaction((transaction) async {
      final queueResult = await transaction.query(
        'sync_queue',
        where: 'id = ?',
        whereArgs: [queueId],
        limit: 1,
      );
      if (queueResult.isEmpty) return;
      final operation = queueResult.first;
      final uid = operation['uid'] as String;
      final recordId = operation['record_id'] as String;
      final revision = operation['revision'] as int;
      final operationType = operation['operation'] as String;
      final recordResult = await transaction.query(
        'records',
        columns: ['revision'],
        where: 'uid = ? AND id = ?',
        whereArgs: [uid, recordId],
        limit: 1,
      );
      if (recordResult.isNotEmpty) {
        final currentRevision = recordResult.first['revision'] as int;
        if (currentRevision == revision) {
          if (operationType == 'delete') {
            // الاحتفاظ بسجل الحذف محليًا لمنع استعادته مرة أخرى.
            await transaction.update(
              'records',
              {'is_deleted': 1, 'sync_status': 'synced'},
              where: 'uid = ? AND id = ?',
              whereArgs: [uid, recordId],
            );
          } else {
            await transaction.update(
              'records',
              {'sync_status': 'synced'},
              where: 'uid = ? AND id = ?',
              whereArgs: [uid, recordId],
            );
          }
        }
      }
      await transaction.delete(
        'sync_queue',
        where: 'id = ?',
        whereArgs: [queueId],
      );
    });
  }

  Future<void> saveUserProfile({
    required String uid,
    required Map<String, dynamic> data,
  }) async {
    final now = DateTime.now();
    await _db.insert('user_profiles', {
      'uid': uid,
      'data': jsonEncode(_encodeMap(data)),
      'updated_at': now.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, dynamic>?> getUserProfile({required String uid}) async {
    final result = await _db.query(
      'user_profiles',
      where: 'uid = ?',
      whereArgs: [uid],
      limit: 1,
    );
    if (result.isEmpty) return null;
    return _decodeMap(result.first['data'] as String);
  }

  Future<void> enqueueProfileUpdate({
    required String uid,
    required Map<String, dynamic> data,
  }) async {
    final now = DateTime.now();
    final payload = Map<String, dynamic>.from(data);
    final encodedPayload = jsonEncode(_encodeMap(payload));
    await _db.insert('sync_queue', {
      'uid': uid,
      'record_id': uid,
      'type': 'user_profile',
      'operation': 'profile_update',
      'payload': encodedPayload,
      'revision': now.microsecondsSinceEpoch,
      'created_at': now.toIso8601String(),
    });
  }

  Future<void> increaseRetryCount({
    required int queueId,
    required String error,
  }) async {
    await _db.rawUpdate(
      '''
      UPDATE sync_queue
      SET retry_count = retry_count + 1,
          last_error = ?
      WHERE id = ?
      ''',
      [error, queueId],
    );
  }

  Future<int> getPendingCount({required String uid}) async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) AS count FROM sync_queue WHERE uid = ?',
      [uid],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<List<Map<String, dynamic>>> getAllRecords({
    required String uid,
  }) async {
    final result = await _db.query(
      'records',
      where: 'uid = ? AND is_deleted = 0',
      whereArgs: [uid],
      orderBy: 'updated_at DESC',
    );
    return result.map((row) {
      final data = _decodeMap(row['data'] as String);
      return {'id': row['id'], 'type': row['type'], 'data': data};
    }).toList();
  }

  Future<List<Map<String, dynamic>>> getDeletedRecords({
    required String uid,
  }) async {
    final result = await _db.query(
      'records',
      where: 'uid = ? AND is_deleted = 1',
      whereArgs: [uid],
    );
    return result.map((row) {
      final data = _decodeMap(row['data'] as String);

      return {'id': row['id'], 'type': row['type'], 'data': data};
    }).toList();
  }

  Future<Set<String>> getAllRecordIds({required String uid}) async {
    final result = await _db.query(
      'records',
      columns: ['id'],
      where: 'uid = ?',
      whereArgs: [uid],
    );
    final ids = <String>{};
    for (final row in result) {
      final id = row['id']?.toString();
      if (id != null && id.isNotEmpty) {
        ids.add(id);
      }
    }
    return ids;
  }

  Future<void> ensureProjectStateRecord({required String uid}) async {
    final now = DateTime.now();
    await _db.transaction((transaction) async {
      final stateRows = await transaction.query(
        'project_state',
        where: 'uid = ?',
        whereArgs: [uid],
        limit: 1,
      );
      if (stateRows.isEmpty) return;
      final existingRecord = await transaction.query(
        'records',
        columns: ['id'],
        where: 'uid = ? AND id = ?',
        whereArgs: [uid, projectStateRecordId],
        limit: 1,
      );
      if (existingRecord.isNotEmpty) return;
      await _saveProjectStateRecordInTransaction(
        transaction: transaction,
        uid: uid,
        sqlState: Map<String, dynamic>.from(stateRows.first),
        now: now,
      );
    });
  }

  Future<void> updateRecordDataAfterSync({
    required String uid,
    required String documentId,
    required int revision,
    required Map<String, dynamic> data,
    bool notify = true,
  }) async {
    final encodedData = jsonEncode(_encodeMap(data));
    await _db.transaction((transaction) async {
      final result = await transaction.update(
        'records',
        {'data': encodedData, 'sync_status': 'synced'},
        where: 'uid = ? AND id = ? AND revision = ?',
        whereArgs: [uid, documentId, revision],
      );
      if (result == 0) return;
      if (documentId == projectStateRecordId &&
          data['type']?.toString() == 'project_state') {
        final sqlState = _projectStateSqlRowFromData(uid: uid, data: data);
        await transaction.insert(
          'project_state',
          sqlState,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    if (!notify) return;
    final record = await _db.query(
      'records',
      columns: ['type'],
      where: 'uid = ? AND id = ? AND revision = ?',
      whereArgs: [uid, documentId, revision],
      limit: 1,
    );
    if (record.isNotEmpty) {
      final type = record.first['type'] as String;
      await _notifyChanges(uid, type);
      if (type == 'project_state') {
        await _notifyProjectStateChanged(uid);
      }
    }
  }

  Future<void> refreshRecordsStream({
    required String uid,
    required String type,
  }) async {
    await _notifyChanges(uid, type);
    if (type == 'project_state') {
      await _notifyProjectStateChanged(uid);
    }
  }

  Future<int> replaceAllRecords({
    required String uid,
    required List<Map<String, dynamic>> records,
  }) async {
    final now = DateTime.now();
    final importedTypes = <String>{};
    final preparedRecords = <Map<String, dynamic>>[];
    final ids = <String>{};
    // Validate and prepare all records before changing the database.
    for (final record in records) {
      final id = record['id']?.toString();
      final type = record['type']?.toString();
      final rawData = record['data'];
      if (id == null ||
          id.trim().isEmpty ||
          type == null ||
          type.trim().isEmpty ||
          rawData is! Map) {
        throw Exception('Invalid backup record.');
      }
      final normalizedType = type.trim().toLowerCase();
      // Never restore account profile records from a project backup.
      if (normalizedType == 'profile' ||
          normalizedType == 'user_profile' ||
          normalizedType == 'user_profiles') {
        continue;
      }
      if (!ids.add(id)) {
        throw Exception('Duplicate record ID: $id');
      }
      final data = Map<String, dynamic>.from(rawData);
      data['type'] = type;
      // Encode before deleting existing records.
      final encodedData = jsonEncode(_encodeMap(data));
      preparedRecords.add({
        'id': id,
        'type': type,
        'data': data,
        'encodedData': encodedData,
      });
    }
    await _db.transaction((transaction) async {
      // 1. Remove old project records.
      await transaction.delete('records', where: 'uid = ?', whereArgs: [uid]);
      // 2. Remove old project sync operations.
      // Keep pending profile updates because account data must remain intact.
      await transaction.delete(
        'sync_queue',
        where: "uid = ? AND operation != 'profile_update'",
        whereArgs: [uid],
      );
      // 3. Remove the old project state.
      await transaction.delete(
        'project_state',
        where: 'uid = ?',
        whereArgs: [uid],
      );
      // 4. Restore records using their original IDs.
      for (final record in preparedRecords) {
        final id = record['id'] as String;
        final type = record['type'] as String;
        final data = record['data'] as Map<String, dynamic>;
        final encodedData = record['encodedData'] as String;
        final updatedAt = _dateValueToSql(data['updatedAt'], fallback: now);
        await transaction.insert('records', {
          'uid': uid,
          'id': id,
          'type': type,
          'data': encodedData,
          'updated_at': updatedAt,
          'revision': 1,
          'is_deleted': 0,
          'sync_status': 'pending',
        });
        await transaction.insert('sync_queue', {
          'uid': uid,
          'record_id': id,
          'type': type,
          'operation': 'restore',
          'payload': encodedData,
          'revision': 1,
          'created_at': now.toIso8601String(),
        });
        importedTypes.add(type);
        // Keep the SQL project_state table synchronized with its record.
        if (type == 'project_state' && id == projectStateRecordId) {
          final sqlState = _projectStateSqlRowFromData(uid: uid, data: data);
          await transaction.insert(
            'project_state',
            sqlState,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
    // 5. Refresh all existing record streams for this user.
    final existingControllerKeys = _controllers.keys
        .where((key) => key.startsWith('${uid}_'))
        .toList();
    for (final key in existingControllerKeys) {
      final type = key.substring(uid.length + 1);
      await _notifyChanges(uid, type);
    }
    // 6. Notify imported record types.
    for (final type in importedTypes) {
      if (!existingControllerKeys.contains(_streamKey(uid, type))) {
        await _notifyChanges(uid, type);
      }
    }
    // 7. Refresh project state listeners.
    await _notifyProjectStateChanged(uid);
    return preparedRecords.length;
  }

  Future<void> upsertRemoteRecord({
    required String uid,
    required String documentId,
    required String type,
    required Map<String, dynamic> data,
    bool notify = true,
  }) async {
    final now = DateTime.now();
    bool wasUpdated = false;
    await _db.transaction((transaction) async {
      final existing = await transaction.query(
        'records',
        columns: ['revision', 'sync_status', 'is_deleted', 'updated_at'],
        where: 'uid = ? AND id = ?',
        whereArgs: [uid, documentId],
        limit: 1,
      );
      DateTime? remoteDate;
      final remoteUpdatedAt = data['updatedAt'];
      if (remoteUpdatedAt is Timestamp) {
        remoteDate = remoteUpdatedAt.toDate();
      } else if (remoteUpdatedAt is DateTime) {
        remoteDate = remoteUpdatedAt;
      } else if (remoteUpdatedAt is String) {
        remoteDate = DateTime.tryParse(remoteUpdatedAt);
      }
      if (existing.isNotEmpty) {
        final current = existing.first;
        if (current['sync_status'] == 'pending') return;
        if ((current['is_deleted'] as num).toInt() == 1) return;
        final localDate = DateTime.tryParse(
          current['updated_at']?.toString() ?? '',
        );
        if (remoteDate == null) return;
        if (localDate != null && !remoteDate.isAfter(localDate)) {
          return;
        }
      }
      final recordData = Map<String, dynamic>.from(data);
      recordData['type'] = type;
      final savedDate = remoteDate ?? now;
      final revision = existing.isEmpty
          ? 1
          : (existing.first['revision'] as int? ?? 1);
      await transaction.insert('records', {
        'uid': uid,
        'id': documentId,
        'type': type,
        'data': jsonEncode(_encodeMap(recordData)),
        'updated_at': savedDate.toIso8601String(),
        'revision': revision,
        'is_deleted': 0,
        'sync_status': 'synced',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      if (type == 'project_state' && documentId == projectStateRecordId) {
        final sqlState = _projectStateSqlRowFromData(
          uid: uid,
          data: recordData,
        );
        await transaction.insert(
          'project_state',
          sqlState,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      wasUpdated = true;
    });
    if (notify && wasUpdated) {
      await _notifyChanges(uid, type);
      if (type == 'project_state' && documentId == projectStateRecordId) {
        await _notifyProjectStateChanged(uid);
      }
    }
  }

  static const String projectStateRecordId = 'project_state_current';

  String _dateValueToSql(dynamic value, {DateTime? fallback}) {
    if (value is Timestamp) {
      return value.toDate().toIso8601String();
    }
    if (value is DateTime) {
      return value.toIso8601String();
    }
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed.toIso8601String();
    }
    return (fallback ?? DateTime.now()).toIso8601String();
  }

  DateTime? _readDateTime(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  Future<void> _saveProjectStateRecordInTransaction({
    required Transaction transaction,
    required String uid,
    required Map<String, dynamic> sqlState,
    required DateTime now,
  }) async {
    final data = _projectStateDataFromSqlRow(sqlState);
    await _saveRecordInTransaction(
      transaction: transaction,
      uid: uid,
      id: projectStateRecordId,
      type: 'project_state',
      data: data,
      now: now,
    );
  }

  Future<String> createNewProject({
    required String uid,
    required double openingCash,
  }) async {
    final now = DateTime.now();
    final archiveId = 'project_archive_${now.microsecondsSinceEpoch}';
    final newProjectId = 'project_${now.microsecondsSinceEpoch}';
    final changedTypes = <String>{
      'partner',
      'partner_summary',
      'tracker',
      'project_archive',
      'project_state',
    };
    await _db.transaction((transaction) async {
      final partnerRows = await transaction.query(
        'records',
        where: 'uid = ? AND type = ? AND is_deleted = 0',
        whereArgs: [uid, 'partner'],
      );
      final trackerRows = await transaction.query(
        'records',
        where: 'uid = ? AND type = ? AND is_deleted = 0',
        whereArgs: [uid, 'tracker'],
      );
      final customerRows = await transaction.query(
        'records',
        where: 'uid = ? AND type = ? AND is_deleted = 0',
        whereArgs: [uid, 'customer'],
      );
      final summaryRows = await transaction.query(
        'records',
        where: 'uid = ? AND id = ? AND is_deleted = 0',
        whereArgs: [uid, 'application_capital_summary'],
        limit: 1,
      );
      final stateRows = await transaction.query(
        'project_state',
        where: 'uid = ?',
        whereArgs: [uid],
        limit: 1,
      );
      // حفظ نسخة الشركاء قبل تغيير رأس المال.
      final partnersSnapshot = <Map<String, dynamic>>[];
      for (final row in partnerRows) {
        partnersSnapshot.add({
          'id': row['id'],
          'data': _decodeMap(row['data'] as String),
        });
      }
      final trackerSnapshot = <Map<String, dynamic>>[];
      for (final row in trackerRows) {
        trackerSnapshot.add({
          'id': row['id'],
          'data': _decodeMap(row['data'] as String),
        });
      }
      Map<String, dynamic>? summarySnapshot;
      if (summaryRows.isNotEmpty) {
        summarySnapshot = _decodeMap(summaryRows.first['data'] as String);
      }
      Map<String, dynamic>? previousProjectState;
      if (stateRows.isNotEmpty) {
        previousProjectState = Map<String, dynamic>.from(stateRows.first);
      }
      DateTime? projectStartDate;
      // قراءة تاريخ بداية المشروع الحالي، حتى لو كان المشروع الأول.
      projectStartDate = _readDateTime(previousProjectState?['started_at']);
      // لو غير موجود، نستخدم أقدم createdAt للشركاء.
      if (projectStartDate == null) {
        for (final partner in partnersSnapshot) {
          final data = Map<String, dynamic>.from(partner['data'] as Map);

          final createdAt = _readDateTime(data['createdAt']);

          if (createdAt == null) continue;

          if (projectStartDate == null ||
              createdAt.isBefore(projectStartDate)) {
            projectStartDate = createdAt;
          }
        }
      }
      projectStartDate ??= now;
      double openingCollected = 0;
      double openingPurchasePrices = 0;
      for (final row in customerRows) {
        final data = _decodeMap(row['data'] as String);
        final isDownPaymentPaid = data['isDownPaymentPaid'] == true;
        final downPayment = _toDouble(data['downPayment']);
        final downPaymentPaidAmount = _toDouble(data['downPaymentPaidAmount']);
        final collectedDownPayment = isDownPaymentPaid
            ? (downPaymentPaidAmount > 0 ? downPaymentPaidAmount : downPayment)
            : 0.0;
        final totalPaid = collectedDownPayment + _toDouble(data['paidValue']);
        openingCollected += totalPaid;
        openingPurchasePrices += _toDouble(data['purchasePrice']);
      }
      double oldTrackerBalance = 0;
      for (final tracker in trackerSnapshot) {
        final data = Map<String, dynamic>.from(tracker['data'] as Map);
        oldTrackerBalance +=
            _toDouble(data['incomeAmount']) - _toDouble(data['expenseAmount']);
      }
      final preservedOpeningCash = openingCash;
      double totalNewCapital = 0;
      for (final partner in partnersSnapshot) {
        final data = Map<String, dynamic>.from(partner['data'] as Map);
        totalNewCapital += _toDouble(
          data['partnerNewCapital'] ?? data['mainCapital'],
        );
      }
      final previousHomeNewCapital = _toDouble(
        summarySnapshot?['homeNewCapital'] ??
            summarySnapshot?['applicationCapital'],
      );
      // بيانات المشروع القديم.
      final archiveData = <String, dynamic>{
        'archiveId': archiveId,
        'projectId': previousProjectState?['project_id'] ?? 'initial_project',
        'startDate': projectStartDate,
        'endDate': now,
        'archivedAt': now,
        'partners': partnersSnapshot,
        'tracker': trackerSnapshot,
        'partnerSummary': summarySnapshot,
        'previousProjectState': previousProjectState,
        'profitBaseline':
            previousProjectState?['profit_baseline'] ?? previousHomeNewCapital,
        'openingCash': preservedOpeningCash,
        'openingCollected': openingCollected,
        'openingPurchasePrices': openingPurchasePrices,
        'oldTrackerBalance': oldTrackerBalance,
        'isUndone': false,
        'newProjectId': newProjectId,
      };
      // نقل رأس المال الجديد لكل شريك إلى رأس المال الأساسي.
      for (final partner in partnersSnapshot) {
        final id = partner['id'].toString();
        final data = Map<String, dynamic>.from(partner['data'] as Map);
        final newCapital = _toDouble(
          data['partnerNewCapital'] ?? data['mainCapital'],
        );
        final capitalPercentage = totalNewCapital > 0
            ? (newCapital / totalNewCapital) * 100
            : 0.0;
        data['mainCapital'] = newCapital;
        data['partnersPercentage'] = capitalPercentage;
        data['partnerNetProfit'] = 0.0;
        data['partnerNewCapital'] = newCapital;
        await _saveRecordInTransaction(
          transaction: transaction,
          uid: uid,
          id: id,
          type: 'partner',
          data: data,
          now: now,
        );
      }
      // تصفير الأرباح للمشروع الجديد.
      final updatedSummary = <String, dynamic>{
        ...?summarySnapshot,
        'applicationCapital': totalNewCapital,
        'homeNewCapital': totalNewCapital,
        'totalProfit': 0.0,
        'totalPartnerNetProfit': 0.0,
        'secondaryProfitTotal': 0.0,
        'profitBaseline': totalNewCapital,
        'projectId': newProjectId,
        'projectStartedAt': now,
      };
      await _saveRecordInTransaction(
        transaction: transaction,
        uid: uid,
        id: 'application_capital_summary',
        type: 'partner_summary',
        data: updatedSummary,
        now: now,
      );
      // حذف سجلات التراكر القديمة مع تسجيل عمليات المزامنة.
      for (final tracker in trackerSnapshot) {
        await _deleteRecordInTransaction(
          transaction: transaction,
          uid: uid,
          id: tracker['id'].toString(),
          type: 'tracker',
          now: now,
        );
      }
      // بداية المشروع الجديد.
      final newProjectState = {
        'uid': uid,
        'project_id': newProjectId,
        'started_at': now.toIso8601String(),
        'profit_baseline': totalNewCapital,
        'opening_cash': preservedOpeningCash,
        'opening_collected': openingCollected,
        'opening_purchase_prices': openingPurchasePrices,
        'opening_main_capital': totalNewCapital,
        'updated_at': now.toIso8601String(),
      };
      await transaction.insert(
        'project_state',
        newProjectState,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _saveProjectStateRecordInTransaction(
        transaction: transaction,
        uid: uid,
        sqlState: newProjectState,
        now: now,
      );
      // حفظ الإصدارات بعد إنشاء المشروع الجديد لاستخدامها في Undo.
      final partnerRevisionRows = await transaction.query(
        'records',
        columns: ['id', 'revision'],
        where: 'uid = ? AND type = ? AND is_deleted = 0',
        whereArgs: [uid, 'partner'],
      );
      final trackerRevisionRows = await transaction.query(
        'records',
        columns: ['id', 'revision'],
        where: 'uid = ? AND type = ?',
        whereArgs: [uid, 'tracker'],
      );
      final summaryRevisionRows = await transaction.query(
        'records',
        columns: ['id', 'revision'],
        where: 'uid = ? AND id = ?',
        whereArgs: [uid, 'application_capital_summary'],
        limit: 1,
      );
      archiveData['postResetPartnerRevisions'] = {
        for (final row in partnerRevisionRows)
          row['id'].toString(): row['revision'],
      };
      archiveData['postResetTrackerRevisions'] = {
        for (final row in trackerRevisionRows)
          row['id'].toString(): row['revision'],
      };
      archiveData['postResetSummaryRevision'] = summaryRevisionRows.isEmpty
          ? null
          : summaryRevisionRows.first['revision'];
      // حفظ الأرشيف كعملية Save حتى تتم مزامنته مع Firebase.
      await _saveRecordInTransaction(
        transaction: transaction,
        uid: uid,
        id: archiveId,
        type: 'project_archive',
        data: archiveData,
        now: now,
      );
    });
    for (final type in changedTypes) {
      await _notifyChanges(uid, type);
    }
    await _notifyProjectStateChanged(uid);
    return archiveId;
  }

  Future<void> undoNewProject({
    required String uid,
    required String archiveId,
  }) async {
    final now = DateTime.now();
    final changedTypes = <String>{
      'partner',
      'partner_summary',
      'tracker',
      'project_archive',
    };
    await _db.transaction((transaction) async {
      // 1. Read the archive.
      final archiveRows = await transaction.query(
        'records',
        where: 'uid = ? AND id = ? AND type = ? AND is_deleted = 0',
        whereArgs: [uid, archiveId, 'project_archive'],
        limit: 1,
      );
      if (archiveRows.isEmpty) {
        throw StateError('Project archive was not found.');
      }
      final archiveData = _decodeMap(archiveRows.first['data'] as String);
      if (archiveData['isUndone'] == true) {
        throw StateError('This project has already been restored.');
      }
      // 2. Make sure this is still the current project.
      final stateRows = await transaction.query(
        'project_state',
        where: 'uid = ?',
        whereArgs: [uid],
        limit: 1,
      );
      if (stateRows.isEmpty) {
        throw StateError('Current project information is missing.');
      }
      final currentProjectId = stateRows.first['project_id']?.toString();
      final expectedProjectId = archiveData['newProjectId']?.toString();
      if (currentProjectId != expectedProjectId) {
        throw StateError('A newer project exists. Undo cannot be completed.');
      }
      // 3. Validate partners.
      final expectedPartnerRevisions = Map<String, dynamic>.from(
        archiveData['postResetPartnerRevisions'] as Map? ?? {},
      );
      final partnersSnapshot = archiveData['partners'];
      if (partnersSnapshot is! List) {
        throw StateError('Invalid partners archive data.');
      }
      final archivedPartnersById = <String, Map<String, dynamic>>{};
      double archivedTotalNewCapital = 0;
      for (final item in partnersSnapshot) {
        if (item is! Map) continue;
        final id = item['id']?.toString();
        final rawData = item['data'];
        if (id == null || id.isEmpty || rawData is! Map) {
          throw StateError('Invalid archived partner record.');
        }
        final archivedData = Map<String, dynamic>.from(rawData);
        archivedPartnersById[id] = archivedData;
        archivedTotalNewCapital += _toDouble(
          archivedData['partnerNewCapital'] ?? archivedData['mainCapital'],
        );
      }
      final currentPartnerRows = await transaction.query(
        'records',
        columns: ['id', 'revision', 'is_deleted', 'data'],
        where: 'uid = ? AND type = ? AND is_deleted = 0',
        whereArgs: [uid, 'partner'],
      );
      if (currentPartnerRows.length != expectedPartnerRevisions.length) {
        throw StateError(
          'Partners have changed since the new project started.',
        );
      }
      if (currentPartnerRows.length != archivedPartnersById.length) {
        throw StateError('Partner archive does not match current partners.');
      }
      for (final row in currentPartnerRows) {
        final id = row['id'].toString();
        final expectedRevision = expectedPartnerRevisions[id];
        if (expectedRevision == null) {
          throw StateError(
            'Partner $id was not found in the project snapshot.',
          );
        }
        final archivedData = archivedPartnersById[id];
        if (archivedData == null) {
          throw StateError('Archived partner $id was not found.');
        }
        if ((row['is_deleted'] as num).toInt() != 0) {
          throw StateError('Partner $id has been deleted. Undo was cancelled.');
        }
        final currentData = _decodeMap(row['data'] as String);
        final expectedData = Map<String, dynamic>.from(archivedData);
        final closingCapital = _toDouble(
          expectedData['partnerNewCapital'] ?? expectedData['mainCapital'],
        );
        final expectedPercentage = archivedTotalNewCapital > 0
            ? (closingCapital / archivedTotalNewCapital) * 100
            : 0.0;
        // Expected partner data after creating the new project.
        expectedData['mainCapital'] = closingCapital;
        expectedData['partnersPercentage'] = expectedPercentage;
        expectedData['partnerNetProfit'] = 0.0;
        expectedData['partnerNewCapital'] = closingCapital;
        if (!_partnerBaseDataMatches(
          archivedData: expectedData,
          currentData: currentData,
        )) {
          _debugPartnerDifferences(
            partnerId: id,
            expectedData: expectedData,
            currentData: currentData,
          );
          throw StateError(
            'Partner $id has actual data changes. Undo was cancelled.',
          );
        }
        final currentRevision = (row['revision'] as num).toInt();
        final expected = (expectedRevision as num).toInt();
        if (currentRevision != expected) {
          print(
            'UNDO: Partner $id revision changed from '
            '$expected to $currentRevision, '
            'but partner base data is unchanged.',
          );
        }
      }
      print('UNDO: Partner validation passed.');
      // 4. Validate tracker revisions.
      final expectedTrackerRevisions = Map<String, dynamic>.from(
        archiveData['postResetTrackerRevisions'] as Map? ?? {},
      );
      final currentTrackerRows = await transaction.query(
        'records',
        columns: ['id', 'revision'],
        where: 'uid = ? AND type = ?',
        whereArgs: [uid, 'tracker'],
      );
      if (currentTrackerRows.length != expectedTrackerRevisions.length) {
        throw StateError(
          'Tracker records have changed since the new project started.',
        );
      }
      for (final row in currentTrackerRows) {
        final id = row['id'].toString();
        final expectedRevision = expectedTrackerRevisions[id];
        if (expectedRevision == null ||
            (row['revision'] as num).toInt() !=
                (expectedRevision as num).toInt()) {
          throw StateError('Tracker data has changed. Undo was cancelled.');
        }
      }
      // 5. Validate partner summary data.
      final expectedSummaryRevision = archiveData['postResetSummaryRevision'];
      final currentSummaryRows = await transaction.query(
        'records',
        columns: ['revision', 'data', 'is_deleted'],
        where: 'uid = ? AND id = ?',
        whereArgs: [uid, 'application_capital_summary'],
        limit: 1,
      );
      if (currentSummaryRows.isEmpty) {
        throw StateError('Financial summary is missing. Undo was cancelled.');
      }
      final currentSummaryRow = currentSummaryRows.first;
      if ((currentSummaryRow['is_deleted'] as num).toInt() != 0) {
        throw StateError('Financial summary was deleted. Undo was cancelled.');
      }
      final currentSummaryRevision = (currentSummaryRow['revision'] as num)
          .toInt();
      final expectedRevision = (expectedSummaryRevision as num?)?.toInt();
      final summarySnapshot = archiveData['partnerSummary'];
      if (summarySnapshot is! Map) {
        throw StateError('Invalid archived financial summary.');
      }
      final expectedSummaryData = Map<String, dynamic>.from(summarySnapshot);
      final expectedTotalCapital = archivedTotalNewCapital;
      expectedSummaryData['applicationCapital'] = expectedTotalCapital;
      expectedSummaryData['homeNewCapital'] = expectedTotalCapital;
      expectedSummaryData['totalProfit'] = 0.0;
      expectedSummaryData['totalPartnerNetProfit'] = 0.0;
      expectedSummaryData['secondaryProfitTotal'] = 0.0;
      expectedSummaryData['profitBaseline'] = expectedTotalCapital;
      expectedSummaryData['projectId'] = expectedProjectId;
      expectedSummaryData['projectStartedAt'] = archiveData['archivedAt'];
      final currentSummaryData = _decodeMap(
        currentSummaryRow['data'] as String,
      );
      final summaryMatches = _summaryBaseDataMatches(
        expectedData: expectedSummaryData,
        currentData: currentSummaryData,
      );
      if (!summaryMatches) {
        _debugSummaryDifferences(
          expectedData: expectedSummaryData,
          currentData: currentSummaryData,
        );
        throw StateError(
          'Financial summary data has changed. Undo was cancelled.',
        );
      }
      if (expectedRevision != null &&
          currentSummaryRevision != expectedRevision) {
        print(
          'UNDO: Summary revision changed from '
          '$expectedRevision to $currentSummaryRevision, '
          'but summary data is unchanged.',
        );
      }
      print('UNDO: Financial summary validation passed.');
      // 6. Restore partners.
      for (final item in partnersSnapshot) {
        if (item is! Map) continue;
        final id = item['id']?.toString();
        final rawData = item['data'];
        if (id == null || id.isEmpty || rawData is! Map) {
          throw StateError('Invalid archived partner record.');
        }
        await _saveRecordInTransaction(
          transaction: transaction,
          uid: uid,
          id: id,
          type: 'partner',
          data: Map<String, dynamic>.from(rawData),
          now: now,
        );
      }
      // 7. Restore tracker records.
      final trackerSnapshot = archiveData['tracker'];
      if (trackerSnapshot is! List) {
        throw StateError('Invalid tracker archive data.');
      }
      for (final item in trackerSnapshot) {
        if (item is! Map) continue;
        final id = item['id']?.toString();
        final rawData = item['data'];
        if (id == null || id.isEmpty || rawData is! Map) {
          throw StateError('Invalid archived tracker record.');
        }
        await _saveRecordInTransaction(
          transaction: transaction,
          uid: uid,
          id: id,
          type: 'tracker',
          data: Map<String, dynamic>.from(rawData),
          now: now,
        );
      }
      // 8. Restore the old financial summary.
      final summarySnapshot1 = archiveData['partnerSummary'];
      if (summarySnapshot1 is Map) {
        await _saveRecordInTransaction(
          transaction: transaction,
          uid: uid,
          id: 'application_capital_summary',
          type: 'partner_summary',
          data: Map<String, dynamic>.from(summarySnapshot),
          now: now,
        );
      } else {
        await _deleteRecordInTransaction(
          transaction: transaction,
          uid: uid,
          id: 'application_capital_summary',
          type: 'partner_summary',
          now: now,
        );
      }
      // 9. Restore the previous project state locally and in the sync queue.
      final previousProjectState = archiveData['previousProjectState'];
      if (previousProjectState is Map) {
        final restoredState = Map<String, dynamic>.from(previousProjectState);
        await transaction.insert(
          'project_state',
          restoredState,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await _saveProjectStateRecordInTransaction(
          transaction: transaction,
          uid: uid,
          sqlState: restoredState,
          now: now,
        );
      } else {
        await transaction.delete(
          'project_state',
          where: 'uid = ?',
          whereArgs: [uid],
        );
        await _deleteRecordInTransaction(
          transaction: transaction,
          uid: uid,
          id: projectStateRecordId,
          type: 'project_state',
          now: now,
        );
      }
      // 10. Mark the archive as restored.
      archiveData['isUndone'] = true;
      archiveData['undoneAt'] = now;
      await _saveRecordInTransaction(
        transaction: transaction,
        uid: uid,
        id: archiveId,
        type: 'project_archive',
        data: archiveData,
        now: now,
      );
    });
    // 11. Notify affected streams.
    for (final type in changedTypes) {
      await _notifyChanges(uid, type);
    }
    await _notifyProjectStateChanged(uid);
  }

  Future<Map<String, dynamic>?> getProjectState({required String uid}) async {
    final result = await _db.query(
      'project_state',
      where: 'uid = ?',
      whereArgs: [uid],
      limit: 1,
    );
    if (result.isEmpty) return null;
    return Map<String, dynamic>.from(result.first);
  }

  Future<int> importRecordsWithoutOverwrite({
    required String uid,
    required List<Map<String, dynamic>> records,
  }) async {
    final now = DateTime.now();
    final importedTypes = <String>{};
    int importedCount = 0;
    await _db.transaction((transaction) async {
      for (final record in records) {
        final id = record['id']?.toString();
        final type = record['type']?.toString();
        final rawData = record['data'];
        if (id == null ||
            id.isEmpty ||
            type == null ||
            type.isEmpty ||
            rawData is! Map) {
          continue;
        }
        final existing = await transaction.query(
          'records',
          columns: ['id'],
          where: 'uid = ? AND id = ?',
          whereArgs: [uid, id],
          limit: 1,
        );
        if (existing.isNotEmpty) continue;
        final data = Map<String, dynamic>.from(rawData);
        data['type'] = type;
        final encodedData = jsonEncode(_encodeMap(data));
        await transaction.insert('records', {
          'uid': uid,
          'id': id,
          'type': type,
          'data': encodedData,
          'updated_at': now.toIso8601String(),
          'revision': 1,
          'is_deleted': 0,
          'sync_status': 'pending',
        });
        await transaction.insert('sync_queue', {
          'uid': uid,
          'record_id': id,
          'type': type,
          'operation': 'import',
          'payload': encodedData,
          'revision': 1,
          'created_at': now.toIso8601String(),
        });
        importedTypes.add(type);
        importedCount++;
      }
    });
    for (final type in importedTypes) {
      await _notifyChanges(uid, type);
    }
    return importedCount;
  }

  Future<void> updatePendingOperationPayload({
    required int queueId,
    required int revision,
    required Map<String, dynamic> payload,
  }) async {
    final encodedPayload = jsonEncode(_encodeMap(payload));
    await _db.update(
      'sync_queue',
      {'payload': encodedPayload},
      where: 'id = ? AND revision = ?',
      whereArgs: [queueId, revision],
    );
  }

  Future<void> clearUserData({required String uid}) async {
    await _db.transaction((transaction) async {
      await transaction.delete('records', where: 'uid = ?', whereArgs: [uid]);
      await transaction.delete(
        'sync_queue',
        where: 'uid = ?',
        whereArgs: [uid],
      );
      await transaction.delete(
        'user_profiles',
        where: 'uid = ?',
        whereArgs: [uid],
      );
      await transaction.delete(
        'project_state',
        where: 'uid = ?',
        whereArgs: [uid],
      );
    });
    final projectKey = _projectStateStreamKey(uid);
    final projectController = _projectStateControllers.remove(projectKey);
    if (projectController != null) {
      if (!projectController.isClosed) {
        projectController.add(null);
      }
      await projectController.close();
    }
    final keysToRemove = _controllers.keys
        .where((key) => key.startsWith('${uid}_'))
        .toList();
    for (final key in keysToRemove) {
      final controller = _controllers.remove(key);
      await controller?.close();
    }
  }

  Future<void> close() async {
    for (final controller in _controllers.values) {
      await controller.close();
    }
    _controllers.clear();
    for (final controller in _projectStateControllers.values) {
      await controller.close();
    }
    _projectStateControllers.clear();
    await _database?.close();
    _database = null;
  }
}
