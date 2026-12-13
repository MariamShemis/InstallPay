import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/cubit/customers_state.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/groups/data/model/group_model.dart';

class CustomersCubit extends Cubit<CustomersState> {
  CustomersCubit() : super(const CustomersState()) {
    loadCustomers();
  }

  static const int _pageSize = 20;
  static const String otherGroupFilterId = '__other__';

  int _offset = 0;
  bool _isRequestRunning = false;
  bool _allCustomersLoaded = false;

  Future<void>? _filterLoadFuture;
  Completer<void>? _requestCompleter;

  final Map<String, CustomerModel> _loadedCustomers = {};

  final List<String> _filters = const [
    'All',
    'Paid',
    'Unpaid',
    'Due',
    'Overdue',
  ];

  Future<void> loadCustomers() async {
    if (isClosed || _isRequestRunning) return;

    _isRequestRunning = true;
    _requestCompleter = Completer<void>();

    _offset = 0;
    _loadedCustomers.clear();
    _allCustomersLoaded = false;

    emit(
      state.copyWith(
        isLoading: true,
        isLoadingMore: false,
        hasMore: true,
        totalCustomers: 0,
        allCustomers: [],
        customers: [],
        archivedCustomers: [],
        errorMessage: '',
      ),
    );

    try {
      await TaqseetFirestoreServices.syncFromCloud(type: 'group');
      await TaqseetFirestoreServices.syncFromCloud(type: 'customer');

      if (isClosed) return;

      await _loadGroups();

      final total = await TaqseetFirestoreServices.getLocalRecordsCount(
        type: 'customer',
      );

      final records = await TaqseetFirestoreServices.getLocalRecordsPage(
        type: 'customer',
        limit: _pageSize,
        offset: 0,
      );

      if (isClosed) return;

      _offset = records.length;

      await _processRecords(records);

      if (isClosed) return;

      _allCustomersLoaded = _offset >= total;

      emit(
        state.copyWith(
          isLoading: false,
          totalCustomers: total,
          hasMore: _offset < total,
          errorMessage: '',
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('CustomersCubit load error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!isClosed) {
        emit(
          state.copyWith(
            isLoading: false,
            errorMessage: 'Could not load customers. Please try again.',
          ),
        );
      }
    } finally {
      _isRequestRunning = false;

      if (_requestCompleter != null && !_requestCompleter!.isCompleted) {
        _requestCompleter!.complete();
      }

      _requestCompleter = null;
    }
  }

  Future<void> _loadGroups() async {
    try {
      final records = await TaqseetFirestoreServices.getLocalRecords(
        type: 'group',
      );

      if (isClosed) return;

      final groups = <GroupModel>[];

      for (final record in records) {
        final id = record['id']?.toString() ?? '';

        if (id.isEmpty || id == 'system_other_group') continue;

        groups.add(GroupModel.fromMap(record, id: id));
      }

      groups.sort((a, b) => a.groupTitle.compareTo(b.groupTitle));

      emit(state.copyWith(groups: groups));
    } catch (error) {
      debugPrint('Load customer groups error: $error');
    }
  }

  Future<void> loadMoreCustomers() async {
    if (isClosed ||
        _isRequestRunning ||
        state.isLoading ||
        state.isLoadingMore ||
        !state.hasMore ||
        _filterLoadFuture != null) {
      return;
    }

    _isRequestRunning = true;
    _requestCompleter = Completer<void>();

    emit(state.copyWith(isLoadingMore: true));

    try {
      final records = await TaqseetFirestoreServices.getLocalRecordsPage(
        type: 'customer',
        limit: _pageSize,
        offset: _offset,
      );

      if (isClosed) return;

      if (records.isNotEmpty) {
        _offset += records.length;

        await _processRecords(records);
      }

      if (isClosed) return;

      final total = await TaqseetFirestoreServices.getLocalRecordsCount(
        type: 'customer',
      );

      _allCustomersLoaded = _offset >= total;

      emit(
        state.copyWith(
          isLoadingMore: false,
          totalCustomers: total,
          hasMore: !_allCustomersLoaded,
          errorMessage: '',
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Load more customers error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!isClosed) {
        emit(
          state.copyWith(
            isLoadingMore: false,
            errorMessage: 'Could not load more customers.',
          ),
        );
      }
    } finally {
      _isRequestRunning = false;

      if (_requestCompleter != null && !_requestCompleter!.isCompleted) {
        _requestCompleter!.complete();
      }

      _requestCompleter = null;
    }
  }

  Future<void> _processRecords(List<Map<String, dynamic>> records) async {
    if (isClosed) return;

    for (final record in records) {
      final id = record['id']?.toString() ?? '';

      if (id.isEmpty) continue;

      final customer = CustomerModel.fromMap(record, documentId: id);

      var updatedCustomer = PaymentStatusHelper.updateCustomer(customer);

      if (updatedCustomer.isCompleted && !updatedCustomer.isArchived) {
        updatedCustomer = updatedCustomer.copyWith(
          isArchived: true,
          archivedAt: DateTime.now(),
          archiveReason: 'completed',
        );
      }

      if (!updatedCustomer.isCompleted &&
          updatedCustomer.isArchived &&
          updatedCustomer.archiveReason == 'completed') {
        updatedCustomer = updatedCustomer.copyWith(
          isArchived: false,
          archiveReason: '',
          clearArchivedAt: true,
        );
      }

      // if (_statusNeedsUpdate(customer, updatedCustomer)) {
      //   unawaited(_saveUpdatedCustomerStatus(updatedCustomer));
      // }
      if (_statusNeedsUpdate(customer, updatedCustomer)) {
        await _saveUpdatedCustomerStatus(updatedCustomer);
      }

      _loadedCustomers[id] = updatedCustomer;
    }

    _emitFilteredCustomers();
  }

  Future<void> loadAllCustomers() async {
    if (isClosed) return;

    await _ensureAllCustomersLoaded();

    if (isClosed) return;

    _emitFilteredCustomers();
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
    final firstCharacters = _normalizeCustomerName(first).runes.toList();
    final secondCharacters = _normalizeCustomerName(second).runes.toList();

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

  void _emitFilteredCustomers() {
    if (isClosed) return;

    final activeCustomers = <CustomerModel>[];
    final archivedCustomers = <CustomerModel>[];

    for (final customer in _loadedCustomers.values) {
      if (customer.isArchived) {
        archivedCustomers.add(customer);
      } else {
        activeCustomers.add(customer);
      }
    }

    final query = state.searchQuery.trim().toLowerCase();
    final selectedFilter = _filters[state.selectedFilterIndex];

    final filteredCustomers = <CustomerModel>[];

    for (final customer in activeCustomers) {
      if (!_matchesGroup(customer)) continue;
      if (!_matchesSearch(customer, query)) continue;
      if (!_matchesStatus(customer, selectedFilter)) continue;

      filteredCustomers.add(customer);
    }

    int compareCustomers(CustomerModel a, CustomerModel b) {
      final nameComparison = _compareArabicEnglishNames(
        a.customerName,
        b.customerName,
      );

      if (nameComparison != 0) return nameComparison;

      return a.id.compareTo(b.id);
    }

    activeCustomers.sort(compareCustomers);
    filteredCustomers.sort(compareCustomers);
    archivedCustomers.sort(compareCustomers);
    emit(
      state.copyWith(
        allCustomers: activeCustomers,
        customers: filteredCustomers,
        archivedCustomers: archivedCustomers,
        isLoading: false,
        errorMessage: '',
      ),
    );
  }

  bool _matchesGroup(CustomerModel customer) {
    final selectedGroupId = state.selectedGroupId;

    if (selectedGroupId == '__all__') return true;

    if (selectedGroupId == otherGroupFilterId) {
      for (final group in state.groups) {
        if (customer.groupId == group.id ||
            (customer.groupId.isEmpty &&
                customer.groupName.trim().toLowerCase() ==
                    group.groupTitle.trim().toLowerCase())) {
          return false;
        }
      }

      return true;
    }

    for (final group in state.groups) {
      if (group.id == selectedGroupId) {
        return customer.groupId == group.id ||
            (customer.groupId.isEmpty &&
                customer.groupName.trim().toLowerCase() ==
                    group.groupTitle.trim().toLowerCase());
      }
    }

    return false;
  }

  bool _matchesSearch(CustomerModel customer, String query) {
    if (query.isEmpty) return true;

    final phone1 = customer.phoneNumber1.trim().isNotEmpty
        ? customer.phoneNumber1.trim()
        : customer.customerPhone.trim();

    final phone2 = customer.phoneNumber2.trim();

    return customer.customerName.toLowerCase().contains(query) ||
        phone1.toLowerCase().contains(query) ||
        phone2.toLowerCase().contains(query) ||
        customer.address.toLowerCase().contains(query) ||
        customer.groupName.toLowerCase().contains(query);
  }

  bool _matchesStatus(CustomerModel customer, String filter) {
    if (filter == 'All') return true;

    return customer.status.trim().toLowerCase() == filter.toLowerCase();
  }

  Future<void> searchCustomers(String query) async {
    emit(state.copyWith(searchQuery: query));

    if (query.trim().isNotEmpty) {
      await _ensureAllCustomersLoaded();
    }

    if (isClosed) return;

    _emitFilteredCustomers();
  }

  Future<void> changeFilter(int index) async {
    if (index < 0 || index >= _filters.length) return;

    emit(state.copyWith(selectedFilterIndex: index));

    if (index != 0) {
      await _ensureAllCustomersLoaded();
    }

    if (isClosed) return;

    _emitFilteredCustomers();
  }

  Future<void> changeGroupFilter(String groupId) async {
    emit(state.copyWith(selectedGroupId: groupId));

    if (groupId != '__all__') {
      await _ensureAllCustomersLoaded();
    }

    if (isClosed) return;

    _emitFilteredCustomers();
  }

  Future<void> archiveCustomer(CustomerModel customer) async {
    if (customer.id.isEmpty) return;

    try {
      final archivedCustomer = customer.copyWith(
        isArchived: true,
        archivedAt: DateTime.now(),
        archiveReason: 'manual',
      );

      await TaqseetFirestoreServices.saveRecord(
        type: 'customer',
        documentId: customer.id,
        data: archivedCustomer.toMap(),
      );

      _loadedCustomers[customer.id] = archivedCustomer;
      _emitFilteredCustomers();
    } catch (error) {
      debugPrint('Archive customer error: $error');
      rethrow;
    }
  }

  Future<void> restoreCustomer(CustomerModel customer) async {
    if (customer.id.isEmpty) return;

    try {
      final restoredCustomer = customer.copyWith(
        isArchived: false,
        archiveReason: '',
        clearArchivedAt: true,
      );

      await TaqseetFirestoreServices.saveRecord(
        type: 'customer',
        documentId: customer.id,
        data: restoredCustomer.toMap(),
      );

      _loadedCustomers[customer.id] = restoredCustomer;
      _emitFilteredCustomers();
    } catch (error) {
      debugPrint('Restore customer error: $error');
      rethrow;
    }
  }

  bool _statusNeedsUpdate(
    CustomerModel oldCustomer,
    CustomerModel updatedCustomer,
  ) {
    if (oldCustomer.status.trim().toLowerCase() !=
        updatedCustomer.status.trim().toLowerCase()) {
      return true;
    }

    if (oldCustomer.nextDueDate != updatedCustomer.nextDueDate) {
      return true;
    }

    if (oldCustomer.isArchived != updatedCustomer.isArchived) {
      return true;
    }

    if (oldCustomer.archiveReason != updatedCustomer.archiveReason) {
      return true;
    }

    if (oldCustomer.schedule.length != updatedCustomer.schedule.length) {
      return true;
    }

    for (int i = 0; i < oldCustomer.schedule.length; i++) {
      final oldInstallment = oldCustomer.schedule[i];
      final updatedInstallment = updatedCustomer.schedule[i];

      if (oldInstallment.status.trim().toLowerCase() !=
          updatedInstallment.status.trim().toLowerCase()) {
        return true;
      }

      if (oldInstallment.isPaid != updatedInstallment.isPaid) {
        return true;
      }

      if ((oldInstallment.amount - updatedInstallment.amount).abs() > 0.001) {
        return true;
      }

      if ((oldInstallment.paidAmount - updatedInstallment.paidAmount).abs() >
          0.001) {
        return true;
      }

      if (oldInstallment.paidAtDate != updatedInstallment.paidAtDate) {
        return true;
      }
    }

    return false;
  }

  Future<void> refreshFromLocal() async {
    if (isClosed || _isRequestRunning) return;

    _isRequestRunning = true;
    _requestCompleter = Completer<void>();

    _offset = 0;
    _loadedCustomers.clear();
    _allCustomersLoaded = false;

    emit(
      state.copyWith(
        isLoading: true,
        isLoadingMore: false,
        hasMore: true,
        totalCustomers: 0,
        allCustomers: [],
        customers: [],
        archivedCustomers: [],
        errorMessage: '',
      ),
    );

    try {
      final total = await TaqseetFirestoreServices.getLocalRecordsCount(
        type: 'customer',
      );

      final records = await TaqseetFirestoreServices.getLocalRecordsPage(
        type: 'customer',
        limit: _pageSize,
        offset: 0,
      );

      if (isClosed) return;

      _offset = records.length;

      await _processRecords(records);

      if (isClosed) return;

      _allCustomersLoaded = _offset >= total;

      emit(
        state.copyWith(
          isLoading: false,
          isLoadingMore: false,
          totalCustomers: total,
          hasMore: !_allCustomersLoaded,
          errorMessage: '',
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Refresh customers error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!isClosed) {
        emit(
          state.copyWith(
            isLoading: false,
            isLoadingMore: false,
            errorMessage: 'Could not refresh customers.',
          ),
        );
      }
    } finally {
      _isRequestRunning = false;

      if (_requestCompleter != null && !_requestCompleter!.isCompleted) {
        _requestCompleter!.complete();
      }

      _requestCompleter = null;
    }
  }

  Future<void> _ensureAllCustomersLoaded() async {
    if (isClosed || _allCustomersLoaded) return;

    if (_filterLoadFuture != null) {
      await _filterLoadFuture;
      return;
    }

    final future = _loadAllCustomersForFiltering();

    _filterLoadFuture = future;

    try {
      await future;
    } finally {
      _filterLoadFuture = null;
    }
  }

  Future<void> _loadAllCustomersForFiltering() async {
    try {
      // Wait until any current page request finishes.
      while (_isRequestRunning && !isClosed) {
        final currentRequest = _requestCompleter;

        if (currentRequest == null) break;

        await currentRequest.future;
      }

      if (isClosed || _allCustomersLoaded) return;

      _isRequestRunning = true;
      _requestCompleter = Completer<void>();

      final records = await TaqseetFirestoreServices.getLocalRecords(
        type: 'customer',
      );

      if (isClosed) return;

      _loadedCustomers.clear();

      await _processRecords(records);

      if (isClosed) return;

      _offset = records.length;
      _allCustomersLoaded = true;

      emit(
        state.copyWith(
          totalCustomers: records.length,
          hasMore: false,
          isLoading: false,
          isLoadingMore: false,
          errorMessage: '',
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Load all customers for filtering error: $error');
      debugPrintStack(stackTrace: stackTrace);

      _allCustomersLoaded = false;
    } finally {
      if (_requestCompleter != null && !_requestCompleter!.isCompleted) {
        _requestCompleter!.complete();
      }

      _requestCompleter = null;
      _isRequestRunning = false;
    }
  }

  Future<void> _saveUpdatedCustomerStatus(CustomerModel customer) async {
    if (customer.id.isEmpty) return;

    try {
      await TaqseetFirestoreServices.saveRecord(
        type: 'customer',
        documentId: customer.id,
        data: customer.toMap(),
      );
    } catch (error) {
      debugPrint('Update customer status error: $error');
    }
  }
}
