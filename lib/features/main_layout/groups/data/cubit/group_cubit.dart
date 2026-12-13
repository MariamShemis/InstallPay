import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/groups/data/cubit/group_state.dart';
import 'package:smart_installment_management/features/main_layout/groups/data/model/group_model.dart';

class GroupsCubit extends Cubit<GroupsState> {
  GroupsCubit() : super(GroupsInitial());

  static const String otherGroupId = '__other__';
  static const String otherGroupDocumentId = 'system_other_group';
  static const String otherGroupTitle = 'Other';

  StreamSubscription<List<Map<String, dynamic>>>? _groupsSubscription;
  StreamSubscription<List<Map<String, dynamic>>>? _customersSubscription;

  List<GroupModel> _savedGroups = [];
  List<CustomerModel> _customers = [];
  List<GroupModel> _groups = [];

  GroupModel? _savedOtherGroup;

  bool _hasGroupsSnapshot = false;
  bool _hasCustomersSnapshot = false;

  bool _isInitialSyncing = false;

  bool _otherWritePending = false;

  final Set<String> _pendingMonthlyWrites = {};

  List<GroupModel> get groups => List.unmodifiable(_groups);

  String _monthKey(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}';
  }

  String _normalizeGroupTitle(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  int _arabicLetterOrder(int rune) {
    const arabicOrder = <int, int>{
      0x0627: 1, // ا
      0x0628: 2, // ب
      0x062A: 3, // ت
      0x062B: 4, // ث
      0x062C: 5, // ج
      0x062D: 6, // ح
      0x062E: 7, // خ
      0x062F: 8, // د
      0x0630: 9, // ذ
      0x0631: 10, // ر
      0x0632: 11, // ز
      0x0633: 12, // س
      0x0634: 13, // ش
      0x0635: 14, // ص
      0x0636: 15, // ض
      0x0637: 16, // ط
      0x0638: 17, // ظ
      0x0639: 18, // ع
      0x063A: 19, // غ
      0x0641: 20, // ف
      0x0642: 21, // ق
      0x0643: 22, // ك
      0x0644: 23, // ل
      0x0645: 24, // م
      0x0646: 25, // ن
      0x0647: 26, // ه
      0x0648: 27, // و
      0x064A: 28, // ي
    };

    return arabicOrder[rune] ?? rune + 100;
  }

  int _compareGroupTitles(GroupModel a, GroupModel b) {
    final first = _normalizeGroupTitle(a.groupTitle);
    final second = _normalizeGroupTitle(b.groupTitle);

    final firstRunes = first.runes.toList();
    final secondRunes = second.runes.toList();

    final minLength = firstRunes.length < secondRunes.length
        ? firstRunes.length
        : secondRunes.length;

    for (int i = 0; i < minLength; i++) {
      final firstOrder = _arabicLetterOrder(firstRunes[i]);
      final secondOrder = _arabicLetterOrder(secondRunes[i]);

      if (firstOrder != secondOrder) {
        return firstOrder.compareTo(secondOrder);
      }
    }

    final lengthComparison = firstRunes.length.compareTo(secondRunes.length);

    if (lengthComparison != 0) return lengthComparison;

    return a.id.compareTo(b.id);
  }

  DateTime? _parseDate(String? value) {
    if (value == null || value.trim().isEmpty) return null;

    final text = value.trim();

    final isoDate = DateTime.tryParse(text);

    if (isoDate != null) {
      return DateTime(isoDate.year, isoDate.month, isoDate.day);
    }

    final slashParts = text.split('/');

    if (slashParts.length == 3) {
      final day = int.tryParse(slashParts[0]);
      final month = int.tryParse(slashParts[1]);
      final year = int.tryParse(slashParts[2]);

      if (day != null && month != null && year != null) {
        final date = DateTime(year, month, day);

        if (date.year == year && date.month == month && date.day == day) {
          return date;
        }
      }
    }

    final parts = text.split(RegExp(r'\s+'));

    if (parts.length == 3) {
      final day = int.tryParse(parts[0]);
      final year = int.tryParse(parts[2]);

      const months = {
        'jan': 1,
        'feb': 2,
        'mar': 3,
        'apr': 4,
        'may': 5,
        'jun': 6,
        'jul': 7,
        'aug': 8,
        'sep': 9,
        'oct': 10,
        'nov': 11,
        'dec': 12,
      };

      final monthText = parts[1].toLowerCase();

      final shortMonth = monthText.length >= 3
          ? monthText.substring(0, 3)
          : monthText;

      final month = months[shortMonth];

      if (day != null && year != null && month != null) {
        final date = DateTime(year, month, day);

        if (date.year == year && date.month == month && date.day == day) {
          return date;
        }
      }
    }

    return null;
  }

  void loadGroups() {
    _groupsSubscription?.cancel();
    _customersSubscription?.cancel();

    _hasGroupsSnapshot = false;
    _hasCustomersSnapshot = false;
    _isInitialSyncing = true;

    emit(GroupsLoading());

    try {
      _groupsSubscription =
          TaqseetFirestoreServices.localRecordsStream(type: 'group').listen(
                (records) {
              if (isClosed) return;

              _savedGroups = [];
              _savedOtherGroup = null;

              for (final record in records) {
                final documentId = record['id']?.toString();

                if (documentId == null || documentId.isEmpty) {
                  continue;
                }

                final group = GroupModel.fromMap(
                  record,
                  id: documentId,
                );

                if (_isOtherGroupRecord(documentId, record)) {
                  _savedOtherGroup ??= group.copyWith(id: otherGroupId);
                  continue;
                }

                _savedGroups.add(group);
              }

              _hasGroupsSnapshot = true;
              _recalculateGroups();
            },
            onError: (error) {
              if (isClosed) return;

              debugPrint('Load local groups error: $error');

              emit(GroupsError('Unable to load groups. Please try again.'));
            },
          );

      _customersSubscription =
          TaqseetFirestoreServices.localRecordsStream(type: 'customer').listen(
            (records) {
              if (isClosed) return;

              _customers = [];

              for (final record in records) {
                final documentId = record['id']?.toString();

                if (documentId == null || documentId.isEmpty) {
                  continue;
                }

                _customers.add(
                  CustomerModel.fromMap(record, documentId: documentId),
                );
              }

              _hasCustomersSnapshot = true;
              _recalculateGroups();
            },
            onError: (error) {
              if (isClosed) return;

              debugPrint('Load local customers error: $error');

              emit(GroupsError('Unable to load customers. Please try again.'));
            },
          );

      unawaited(_syncInitialData());
    } catch (error) {
      if (isClosed) return;

      debugPrint('GroupsCubit load error: $error');

      _isInitialSyncing = false;

      emit(GroupsError('Unable to load groups. Please try again.'));
    }
  }
  bool _isOtherGroupRecord(
      String id,
      Map<String, dynamic> data,
      ) {
    final normalizedId = id.trim().toLowerCase();
    final title = data['groupTitle']?.toString().trim().toLowerCase();

    return normalizedId == otherGroupDocumentId ||
        normalizedId == otherGroupId ||
        data['isSystemGroup'] == true ||
        title == 'other' ||
        title == 'أخرى' ||
        title == 'اخرى';
  }

  Future<void> _repairIncompleteGroups() async {
    try {
      final localGroups = await TaqseetFirestoreServices.getLocalRecords(
        type: 'group',
      );

      final localCustomers = await TaqseetFirestoreServices.getLocalRecords(
        type: 'customer',
      );

      for (final localGroup in localGroups) {
        if (isClosed) return;

        final documentId = localGroup['id']?.toString();

        if (documentId == null ||
            documentId.isEmpty ||
            documentId == otherGroupDocumentId) {
          continue;
        }

        final localTitle = localGroup['groupTitle']?.toString().trim() ?? '';

        if (localTitle.isNotEmpty) continue;

        final groupNames = <String>{};

        for (final customer in localCustomers) {
          final customerGroupId = customer['groupId']?.toString().trim() ?? '';

          final customerGroupName =
              customer['groupName']?.toString().trim() ?? '';

          if (customerGroupId == documentId && customerGroupName.isNotEmpty) {
            groupNames.add(customerGroupName);
          }
        }

        if (groupNames.length != 1) {
          debugPrint(
            groupNames.isEmpty
                ? 'No local customer group name found: $documentId'
                : 'Conflicting local customer group names: $documentId',
          );
          continue;
        }

        final recoveredData = Map<String, dynamic>.from(localGroup);

        recoveredData.remove('id');
        recoveredData.remove('type');

        recoveredData['groupTitle'] = groupNames.first;

        await TaqseetFirestoreServices.saveRecord(
          type: 'group',
          documentId: documentId,
          data: recoveredData,
        );

        debugPrint(
          'Group repaired locally: $documentId -> ${groupNames.first}',
        );
      }
    } catch (error, stackTrace) {
      debugPrint('Repair incomplete groups error: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _syncInitialData() async {
    try {
      try {
        await TaqseetFirestoreServices.syncFromCloud(type: 'group');
      } catch (error) {
        debugPrint('Sync groups from cloud error: $error');
      }

      if (isClosed) return;
      try {
        await TaqseetFirestoreServices.syncFromCloud(type: 'customer');
      } catch (error) {
        debugPrint('Sync customers from cloud error: $error');
      }

      if (isClosed) return;

      await _repairIncompleteGroups();
    } catch (error) {
      debugPrint('Initial groups sync error: $error');
    } finally {
      if (!isClosed) {
        _isInitialSyncing = false;
        _recalculateGroups();
      }
    }
  }

  bool _belongsToGroup(CustomerModel customer, GroupModel group) {
    return customer.groupId == group.id ||
        (customer.groupId.isEmpty &&
            customer.groupName.trim().toLowerCase() ==
                group.groupTitle.trim().toLowerCase());
  }

  bool _belongsToAnySavedGroup(CustomerModel customer) {
    for (final group in _savedGroups) {
      if (_belongsToGroup(customer, group)) {
        return true;
      }
    }

    return false;
  }

  Map<String, double> _calculateMonthlyStats(
    List<CustomerModel> customers,
    String monthKey,
  ) {
    double target = 0;
    double collection = 0;

    for (final customer in customers) {
      final contractDate = _parseDate(customer.contractDate);

      if (contractDate != null && _monthKey(contractDate) == monthKey) {
        target += customer.downPayment;
      }

      final downPaymentDate = _parseDate(customer.downPaymentPaidAtDate);

      if (customer.isDownPaymentPaid &&
          downPaymentDate != null &&
          _monthKey(downPaymentDate) == monthKey) {
        collection += customer.downPaymentPaidAmount;
      }

      for (final installment in customer.schedule) {
        final dueDate = _parseDate(installment.dueDate);

        if (dueDate != null && _monthKey(dueDate) == monthKey) {
          target += installment.amount;
        }

        final paymentDate = _parseDate(installment.paidAtDate);

        if (paymentDate != null && _monthKey(paymentDate) == monthKey) {
          collection += installment.paidAmount;
        }
      }
    }

    return {'target': target, 'collection': collection};
  }

  Map<String, dynamic> _updateMonthlyHistory({
    required Map<String, dynamic> oldHistory,
    required String monthKey,
    required double target,
    required double collection,
  }) {
    final history = Map<String, dynamic>.from(oldHistory);
    final oldMonth = history[monthKey];

    final oldTarget = oldMonth is Map
        ? (oldMonth['target'] as num?)?.toDouble() ?? 0.0
        : 0.0;

    final oldCollection = oldMonth is Map
        ? (oldMonth['collection'] as num?)?.toDouble() ?? 0.0
        : 0.0;

    if (oldMonth is Map && oldTarget == target && oldCollection == collection) {
      return history;
    }

    history[monthKey] = {
      'target': target,
      'collection': collection,
      'progress': target <= 0 ? 0.0 : (collection / target).clamp(0.0, 1.0),
      'updatedAt': DateTime.now().toIso8601String(),
    };

    return history;
  }

  void _saveMonthlyStatsIfChanged({
    required GroupModel group,
    required String monthKey,
    required double target,
    required double collection,
  }) {
    if (group.id.isEmpty ||
        group.id == otherGroupId ||
        group.groupTitle.trim().isEmpty) {
      debugPrint(
        'Skipped monthly stats save for incomplete group: ${group.id}',
      );
      return;
    }

    final oldMonth = group.monthlyStats[monthKey];

    final oldTarget = oldMonth is Map
        ? (oldMonth['target'] as num?)?.toDouble() ?? 0.0
        : 0.0;

    final oldCollection = oldMonth is Map
        ? (oldMonth['collection'] as num?)?.toDouble() ?? 0.0
        : 0.0;

    final alreadyCurrent =
        oldTarget == target &&
        oldCollection == collection &&
        group.currentMonthKey == monthKey &&
        group.monthTarget == target &&
        group.monthCollection == collection;

    if (alreadyCurrent) return;

    final writeKey = '${group.id}_$monthKey';

    if (_pendingMonthlyWrites.contains(writeKey)) {
      return;
    }

    final history = _updateMonthlyHistory(
      oldHistory: group.monthlyStats,
      monthKey: monthKey,
      target: target,
      collection: collection,
    );

    final updatedGroup = group.copyWith(
      currentMonthKey: monthKey,
      monthTarget: target,
      monthCollection: collection,
      monthlyStats: history,
    );

    unawaited(_saveMonthlyStats(group: updatedGroup, writeKey: writeKey));
  }

  Future<void> _saveMonthlyStats({
    required GroupModel group,
    required String writeKey,
  }) async {
    _pendingMonthlyWrites.add(writeKey);

    try {
      await TaqseetFirestoreServices.saveRecord(
        type: 'group',
        documentId: group.id,
        data: group.toMap(),
      );
    } catch (error) {
      debugPrint('Save monthly group stats error: $error');
    } finally {
      _pendingMonthlyWrites.remove(writeKey);
    }
  }

  void _saveOtherGroupIfChanged({required GroupModel otherGroup}) {
    if (_otherWritePending) return;

    final oldGroup = _savedOtherGroup;

    bool hasChanged = oldGroup == null;

    if (oldGroup != null) {
      hasChanged =
          oldGroup.clientsCount != otherGroup.clientsCount ||
          oldGroup.dueCount != otherGroup.dueCount ||
          oldGroup.dueTodayCount != otherGroup.dueTodayCount ||
          oldGroup.overdueCount != otherGroup.overdueCount ||
          oldGroup.completedCount != otherGroup.completedCount ||
          oldGroup.totalValue != otherGroup.totalValue ||
          oldGroup.collectedValue != otherGroup.collectedValue ||
          oldGroup.remainingValue != otherGroup.remainingValue ||
          oldGroup.currentMonthKey != otherGroup.currentMonthKey ||
          oldGroup.monthTarget != otherGroup.monthTarget ||
          oldGroup.monthCollection != otherGroup.monthCollection;
    }

    final history = _updateMonthlyHistory(
      oldHistory: oldGroup?.monthlyStats ?? {},
      monthKey: otherGroup.currentMonthKey,
      target: otherGroup.monthTarget,
      collection: otherGroup.monthCollection,
    );

    final oldMonth = oldGroup?.monthlyStats[otherGroup.currentMonthKey];

    if (oldMonth is Map) {
      final oldTarget = (oldMonth['target'] as num?)?.toDouble() ?? 0.0;

      final oldCollection = (oldMonth['collection'] as num?)?.toDouble() ?? 0.0;

      if (oldTarget != otherGroup.monthTarget ||
          oldCollection != otherGroup.monthCollection) {
        hasChanged = true;
      }
    } else {
      hasChanged = true;
    }

    if (!hasChanged) return;

    unawaited(_writeOtherGroup(otherGroup: otherGroup, history: history));
  }

  Future<void> _writeOtherGroup({
    required GroupModel otherGroup,
    required Map<String, dynamic> history,
  }) async {
    if (_otherWritePending) return;

    _otherWritePending = true;

    try {
      await TaqseetFirestoreServices.saveRecord(
        type: 'group',
        documentId: otherGroupDocumentId,
        data: {
          'groupTitle': otherGroupTitle,
          'collectorName': '',
          'collectorPhone': '',
          'address': '',
          'imageUrl': null,
          'clientsCount': otherGroup.clientsCount,
          'dueCount': otherGroup.dueCount,
          'dueTodayCount': otherGroup.dueTodayCount,
          'overdueCount': otherGroup.overdueCount,
          'completedCount': otherGroup.completedCount,
          'totalValue': otherGroup.totalValue,
          'collectedValue': otherGroup.collectedValue,
          'remainingValue': otherGroup.remainingValue,
          'currentMonthKey': otherGroup.currentMonthKey,
          'monthTarget': otherGroup.monthTarget,
          'monthCollection': otherGroup.monthCollection,
          'monthlyStats': history,
          'isSystemGroup': true,
        },
      );
    } catch (error) {
      debugPrint('Save Other group error: $error');
    } finally {
      _otherWritePending = false;
    }
  }

  GroupModel _buildGroupSummary({
    required GroupModel group,
    required List<CustomerModel> customers,
    required String monthKey,
  }) {
    int dueCount = 0;
    int dueTodayCount = 0;
    int overdueCount = 0;
    int completedCount = 0;

    double totalValue = 0;
    double collectedValue = 0;
    double remainingValue = 0;

    for (final customer in customers) {
      totalValue += customer.sellingPrice;
      collectedValue += customer.totalPaid;
      remainingValue += customer.remainingValue;

      final updatedCustomer = PaymentStatusHelper.updateCustomer(customer);

      final status = updatedCustomer.status.trim().toLowerCase();

      if (status == 'due') {
        dueCount++;
        dueTodayCount++;
      } else if (status == 'overdue') {
        dueCount++;
        overdueCount++;
      } else if (status == 'unpaid') {
        dueCount++;
      }

      if (status == 'paid' || updatedCustomer.remainingValue <= 0) {
        completedCount++;
      }
    }

    final monthly = _calculateMonthlyStats(customers, monthKey);

    final monthTarget = monthly['target'] ?? 0.0;
    final monthCollection = monthly['collection'] ?? 0.0;

    final history = _updateMonthlyHistory(
      oldHistory: group.monthlyStats,
      monthKey: monthKey,
      target: monthTarget,
      collection: monthCollection,
    );

    return group.copyWith(
      clientsCount: customers.length,
      dueCount: dueCount,
      dueTodayCount: dueTodayCount,
      overdueCount: overdueCount,
      completedCount: completedCount,
      totalValue: totalValue,
      collectedValue: collectedValue,
      remainingValue: remainingValue,
      currentMonthKey: monthKey,
      monthTarget: monthTarget,
      monthCollection: monthCollection,
      monthlyStats: history,
    );
  }

  void _recalculateGroups() {
    if (isClosed || !_hasGroupsSnapshot || !_hasCustomersSnapshot) {
      return;
    }

    final monthKey = _monthKey(DateTime.now());

    // الاحتفاظ بمجموعة واحدة فقط لكل اسم متطابق.
    final uniqueGroups = <GroupModel>[];

    final groupByTitle = <String, GroupModel>{};

    // ربط ID كل مجموعة مكررة بالمجموعة الأساسية.
    final canonicalIdByOriginalId = <String, String>{};

    for (final group in _savedGroups) {
      final title = group.groupTitle;

      if (title.trim().isEmpty) {
        uniqueGroups.add(group);
        canonicalIdByOriginalId[group.id] = group.id;
        continue;
      }

      final existingGroup = groupByTitle[title];

      if (existingGroup != null) {
        canonicalIdByOriginalId[group.id] = existingGroup.id;
        continue;
      }

      groupByTitle[title] = group;
      uniqueGroups.add(group);
      canonicalIdByOriginalId[group.id] = group.id;
    }

    final customersByGroupId = <String, List<CustomerModel>>{};

    final otherCustomers = <CustomerModel>[];

    for (final customer in _customers) {
      final customerGroupId = customer.groupId;

      String? targetGroupId;

      // الأولوية للـ ID.
      if (customerGroupId.isNotEmpty) {
        targetGroupId = canonicalIdByOriginalId[customerGroupId];
      } else {
        // لو العميل ليس لديه groupId، نستخدم اسم المجموعة فقط.
        for (final group in uniqueGroups) {
          if (customer.groupName == group.groupTitle) {
            targetGroupId = group.id;
            break;
          }
        }
      }

      if (targetGroupId != null) {
        customersByGroupId.putIfAbsent(
          targetGroupId,
              () => [],
        );

        customersByGroupId[targetGroupId]!.add(customer);
      } else {
        otherCustomers.add(customer);
      }
    }

    final updatedGroups = <GroupModel>[];

    for (final group in uniqueGroups) {
      final groupCustomers =
          customersByGroupId[group.id] ?? <CustomerModel>[];

      final updatedGroup = _buildGroupSummary(
        group: group,
        customers: groupCustomers,
        monthKey: monthKey,
      );

      _saveMonthlyStatsIfChanged(
        group: group,
        monthKey: monthKey,
        target: updatedGroup.monthTarget,
        collection: updatedGroup.monthCollection,
      );

      updatedGroups.add(updatedGroup);
    }

    // إنشاء Other مرة واحدة فقط عند وجود عملاء غير مرتبطين بمجموعة.
    if (otherCustomers.isNotEmpty) {
      final otherBaseGroup = GroupModel(
        id: otherGroupId,
        groupTitle: otherGroupTitle,
        collectorName: '',
        collectorPhone: '',
        currentMonthKey: _savedOtherGroup?.currentMonthKey ?? '',
        monthTarget: _savedOtherGroup?.monthTarget ?? 0,
        monthCollection: _savedOtherGroup?.monthCollection ?? 0,
        monthlyStats: _savedOtherGroup?.monthlyStats ?? {},
      );

      final otherGroup = _buildGroupSummary(
        group: otherBaseGroup,
        customers: otherCustomers,
        monthKey: monthKey,
      );

      _saveOtherGroupIfChanged(
        otherGroup: otherGroup,
      );

      updatedGroups.add(otherGroup);
    }

    updatedGroups.sort((a, b) {
      if (a.id == otherGroupId) return 1;
      if (b.id == otherGroupId) return -1;

      return _compareGroupTitles(a, b);
    });

    _groups = updatedGroups;

    emit(GroupsLoaded(List.unmodifiable(_groups)));
  }

  Future<bool> addGroup({
    required String groupTitle,
    required String collectorName,
    required String collectorPhone,
    required String address,
    File? image,
  }) async {
    try {
      emit(GroupsSaving());

      String? imageUrl;

      if (image != null) {
        imageUrl = await LocalImageService.saveImageLocally(image);
      }


      final group = GroupModel(
        groupTitle: groupTitle.trim(),
        collectorName: collectorName.trim(),
        collectorPhone: collectorPhone.trim(),
        address: address.trim(),
        imageUrl: imageUrl,
        localImagePath: imageUrl,
      );

      await TaqseetFirestoreServices.saveRecord(
        type: 'group',
        data: group.toMap(),
      );

      emit(GroupsSaveSuccess());

      return true;
    } catch (error) {
      debugPrint('Add group error: $error');

      emit(GroupsSaveError('Unable to save group. Please try again.'));

      return false;
    }
  }

  Future<void> deleteGroup(String groupId) async {
    if (groupId == otherGroupId || groupId == otherGroupDocumentId) {
      return;
    }

    try {
      await TaqseetFirestoreServices.deleteRecord(
        documentId: groupId,
        type: 'group',
      );
    } catch (error) {
      debugPrint('Delete group error: $error');

      if (isClosed) return;

      emit(GroupsError('Unable to delete group. Please try again.'));
    }
  }

  @override
  Future<void> close() async {
    await _groupsSubscription?.cancel();
    await _customersSubscription?.cancel();

    return super.close();
  }
}
