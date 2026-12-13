import 'package:flutter/cupertino.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/group_details/data/cubit/group_details_state.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/groups/data/model/group_model.dart';

class GroupDetailsCubit extends Cubit<GroupDetailsState> {
  GroupDetailsCubit() : super(GroupDetailsInitial());

  GroupModel? _group;
  List<CustomerModel> _customers = [];

  GroupModel? get group => _group;

  List<CustomerModel> get customers => List.unmodifiable(_customers);
  static const String otherGroupDocumentId = 'system_other_group';

  double get totalValue {
    double total = 0;
    for (final customer in _customers) {
      total += customer.sellingPrice;
    }
    return total;
  }

  double get collectedValue {
    double total = 0;
    for (final customer in _customers) {
      total += customer.totalPaid;
    }
    return total;
  }

  double get remainingValue {
    double total = 0;
    for (final customer in _customers) {
      total += customer.remainingValue;
    }
    return total;
  }

  int get completedCount {
    int count = 0;
    for (final customer in _customers) {
      if (customer.isCompleted) count++;
    }
    return count;
  }

  int get overdueCount {
    int count = 0;
    for (final customer in _customers) {
      if (!customer.isCompleted &&
          customer.status.toLowerCase().contains('overdue')) {
        count++;
      }
    }
    return count;
  }

  // Normalize Arabic and English names before comparison.
  String _normalizeCustomerName(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  int _letterOrder(int rune) {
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

    // Numbers first.
    if (rune >= 0x0030 && rune <= 0x0039) {
      return rune - 0x0030;
    }

    // Arabic letters after numbers.
    if (arabicOrder.containsKey(rune)) {
      return 100 + arabicOrder[rune]!;
    }

    // English letters after Arabic letters.
    if (rune >= 0x0061 && rune <= 0x007A) {
      return 200 + rune - 0x0061;
    }

    // Other characters.
    return 1000 + rune;
  }

  int _compareCustomerNames(CustomerModel first, CustomerModel second) {
    final firstName = _normalizeCustomerName(first.customerName);
    final secondName = _normalizeCustomerName(second.customerName);

    final firstRunes = firstName.runes.toList();
    final secondRunes = secondName.runes.toList();

    final minLength = firstRunes.length < secondRunes.length
        ? firstRunes.length
        : secondRunes.length;

    for (int i = 0; i < minLength; i++) {
      final firstOrder = _letterOrder(firstRunes[i]);
      final secondOrder = _letterOrder(secondRunes[i]);

      if (firstOrder != secondOrder) {
        return firstOrder.compareTo(secondOrder);
      }
    }

    final lengthComparison = firstRunes.length.compareTo(secondRunes.length);

    if (lengthComparison != 0) {
      return lengthComparison;
    }

    return first.id.compareTo(second.id);
  }

  void _sortCustomers() {
    _customers.sort(_compareCustomerNames);
  }

  String _getMonthKey(DateTime date) {
    return DateFormat('yyyy-MM').format(date);
  }

  DateTime? _parseDate(String? value) {
    if (value == null || value.trim().isEmpty) return null;

    final input = value.trim();

    final isoDate = DateTime.tryParse(input);
    if (isoDate != null) return isoDate;

    try {
      return DateFormat('dd/MM/yyyy').parseStrict(input);
    } catch (_) {}

    try {
      return DateFormat('d MMM yyyy', 'en').parseStrict(input);
    } catch (_) {}

    return null;
  }

  Map<String, double> _calculateMonthlyStats(String monthKey) {
    double target = 0;
    double collection = 0;

    for (final customer in _customers) {
      final contractDate = _parseDate(customer.contractDate);

      if (contractDate != null && _getMonthKey(contractDate) == monthKey) {
        target += customer.downPayment;
      }

      final downPaymentDate = _parseDate(customer.downPaymentPaidAtDate);

      if (customer.isDownPaymentPaid &&
          downPaymentDate != null &&
          _getMonthKey(downPaymentDate) == monthKey) {
        collection += customer.downPaymentPaidAmount;
      }

      for (final installment in customer.schedule) {
        final dueDate = _parseDate(installment.dueDate);

        if (dueDate != null && _getMonthKey(dueDate) == monthKey) {
          target += installment.amount;
        }

        final paymentDate = _parseDate(installment.paidAtDate);

        if (paymentDate != null && _getMonthKey(paymentDate) == monthKey) {
          collection += installment.paidAmount;
        }
      }
    }

    return {'target': target, 'collection': collection};
  }

  Future<void> loadDetails(String groupId) async {
    emit(GroupDetailsLoading());

    try {
      final savedGroupRecords = await TaqseetFirestoreServices.getLocalRecords(
        type: 'group',
      );

      final savedGroups = <GroupModel>[];

      for (final record in savedGroupRecords) {
        final documentId = record['id']?.toString() ?? '';

        if (documentId.isEmpty || documentId == otherGroupDocumentId) {
          continue;
        }

        savedGroups.add(GroupModel.fromMap(record, id: documentId));
      }

      final customerRecords = await TaqseetFirestoreServices.getLocalRecords(
        type: 'customer',
      );

      final allCustomers = <CustomerModel>[];

      for (final record in customerRecords) {
        final documentId = record['id']?.toString() ?? '';

        if (documentId.isEmpty) continue;

        final customer = CustomerModel.fromMap(record, documentId: documentId);

        allCustomers.add(PaymentStatusHelper.updateCustomer(customer));
      }

      bool belongsToSavedGroup(CustomerModel customer) {
        for (final savedGroup in savedGroups) {
          if (customer.groupId == savedGroup.id) {
            return true;
          }

          if (customer.groupId.isEmpty &&
              customer.groupName.trim().toLowerCase() ==
                  savedGroup.groupTitle.trim().toLowerCase()) {
            return true;
          }
        }

        return false;
      }

      _customers = [];

      if (groupId == '__other__') {
        for (final customer in allCustomers) {
          if (!belongsToSavedGroup(customer)) {
            _customers.add(customer);
          }
        }

        int paidCount = 0;
        int dueCount = 0;
        int dueTodayCount = 0;
        int overdueCount = 0;

        for (final customer in _customers) {
          final status = customer.status.trim().toLowerCase();

          if (customer.isCompleted ||
              customer.remainingValue <= 0 ||
              status == PaymentStatusHelper.paid) {
            paidCount++;
          } else if (status == PaymentStatusHelper.overdue) {
            overdueCount++;
            dueCount++;
          } else if (status == PaymentStatusHelper.due) {
            dueTodayCount++;
            dueCount++;
          } else {
            dueCount++;
          }
        }

        _group = GroupModel(
          id: '__other__',
          groupTitle: 'Other',
          collectorName: '',
          collectorPhone: '',
          clientsCount: _customers.length,
          completedCount: paidCount,
          dueCount: dueCount,
          dueTodayCount: dueTodayCount,
          overdueCount: overdueCount,
          totalValue: totalValue,
          collectedValue: collectedValue,
          remainingValue: remainingValue,
        );
      } else {
        GroupModel? selectedGroup;

        for (final savedGroup in savedGroups) {
          if (savedGroup.id == groupId) {
            selectedGroup = savedGroup;
            break;
          }
        }

        if (selectedGroup == null) {
          throw Exception('Group not found in local storage.');
        }

        _group = selectedGroup;

        for (final customer in allCustomers) {
          final belongsToThisGroup =
              customer.groupId == groupId ||
              (customer.groupId.isEmpty &&
                  customer.groupName.trim().toLowerCase() ==
                      _group!.groupTitle.trim().toLowerCase());

          if (belongsToThisGroup) {
            _customers.add(customer);
          }
        }

        await _saveGroupStatistics();
      }

      // Sort customers alphabetically in Arabic and English.
      _sortCustomers();

      if (isClosed) return;

      emit(
        GroupDetailsLoaded(
          group: _group!,
          customers: List.unmodifiable(_customers),
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(GroupDetailsError(error.toString()));
    }
  }

  Future<bool> updateGroup({
    required String groupTitle,
    required String collectorName,
    required String collectorPhone,
    required String address,
  }) async {
    final currentGroup = _group;

    if (currentGroup == null ||
        currentGroup.id == '__other__' ||
        currentGroup.groupTitle.trim().isEmpty ||
        groupTitle.trim().isEmpty) {
      return false;
    }

    emit(GroupDetailsSaving());

    try {
      final updatedGroup = currentGroup.copyWith(
        groupTitle: groupTitle.trim(),
        collectorName: collectorName.trim(),
        collectorPhone: collectorPhone.trim(),
        address: address.trim(),
        clientsCount: _customers.length,
        completedCount: completedCount,
        dueCount: _customers.length - completedCount,
        overdueCount: overdueCount,
        totalValue: totalValue,
        collectedValue: collectedValue,
        remainingValue: remainingValue,
      );

      await TaqseetFirestoreServices.saveRecord(
        type: 'group',
        documentId: currentGroup.id,
        data: updatedGroup.toMap(),
      );

      _group = updatedGroup;

      emit(
        GroupDetailsLoaded(
          group: updatedGroup,
          customers: List.unmodifiable(_customers),
        ),
      );

      return true;
    } catch (error) {
      if (!isClosed) {
        emit(GroupDetailsError(error.toString()));
      }
      return false;
    }
  }

  Future<bool> deleteGroup() async {
    final currentGroup = _group;

    if (currentGroup == null || currentGroup.id == '__other__') {
      return false;
    }

    emit(GroupDetailsDeleting());

    try {
      for (final customer in _customers) {
        final updatedCustomer = customer.copyWith(
          groupId: '',
          groupName: 'Other',
        );

        await TaqseetFirestoreServices.saveRecord(
          type: 'customer',
          documentId: customer.id,
          data: updatedCustomer.toMap(),
        );
      }

      await TaqseetFirestoreServices.deleteRecord(
        documentId: currentGroup.id,
        type: 'group',
      );

      _group = null;
      _customers = [];

      return true;
    } catch (error) {
      if (!isClosed) {
        emit(GroupDetailsError(error.toString()));
      }
      return false;
    }
  }

  Future<void> _saveGroupStatistics() async {
    final currentGroup = _group;

    if (currentGroup == null ||
        currentGroup.id == '__other__' ||
        currentGroup.groupTitle.trim().isEmpty) {
      debugPrint(
        'Skipped statistics save for incomplete group: ${currentGroup?.id}',
      );
      return;
    }

    final now = DateTime.now();
    final monthKey = _getMonthKey(now);
    final monthlyValues = _calculateMonthlyStats(monthKey);

    final target = monthlyValues['target'] ?? 0;
    final collection = monthlyValues['collection'] ?? 0;

    final updatedMonthlyStats = <String, dynamic>{
      ...currentGroup.monthlyStats,
      monthKey: <String, dynamic>{
        'target': target,
        'collection': collection,
        'progress': target > 0 ? (collection / target).clamp(0.0, 1.0) : 0.0,
        'updatedAt': DateTime.now().toIso8601String(),
      },
    };

    final updatedGroup = currentGroup.copyWith(
      clientsCount: _customers.length,
      completedCount: completedCount,
      dueCount: _customers.length - completedCount,
      overdueCount: overdueCount,
      totalValue: totalValue,
      collectedValue: collectedValue,
      remainingValue: remainingValue,
      currentMonthKey: monthKey,
      monthTarget: target,
      monthCollection: collection,
      monthlyStats: updatedMonthlyStats,
    );

    await TaqseetFirestoreServices.saveRecord(
      type: 'group',
      documentId: currentGroup.id,
      data: updatedGroup.toMap(),
    );

    _group = updatedGroup;
  }
}
