import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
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

  StreamSubscription<QuerySnapshot>? _customersSubscription;
  StreamSubscription<QuerySnapshot>? _groupsSubscription;

  static const String otherGroupFilterId = '__other__';

  final List<String> _filters = const [
    'All',
    'Paid',
    'Unpaid',
    'Due',
    'Overdue',
  ];

  Future<void> loadCustomers() async {
    await _customersSubscription?.cancel();
    await _groupsSubscription?.cancel();

    if (isClosed) return;

    emit(state.copyWith(isLoading: true, errorMessage: ''));

    try {
      _customersSubscription =
          TaqseetFirestoreServices.recordsStream(type: 'customer').listen(
            (snapshot) {
              if (isClosed) return;

              final activeCustomers = <CustomerModel>[];
              final archivedCustomers = <CustomerModel>[];

              for (final document in snapshot.docs) {
                final customer = CustomerModel.fromMap(
                  document.data() as Map<String, dynamic>,
                  documentId: document.id,
                );

                var updatedCustomer = PaymentStatusHelper.updateCustomer(
                  customer,
                );

                if (updatedCustomer.isCompleted &&
                    !updatedCustomer.isArchived) {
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

                if (_statusNeedsUpdate(customer, updatedCustomer)) {
                  unawaited(_saveUpdatedCustomerStatus(updatedCustomer));
                }

                if (updatedCustomer.isArchived) {
                  archivedCustomers.add(updatedCustomer);
                } else {
                  activeCustomers.add(updatedCustomer);
                }
              }

              archivedCustomers.sort(
                (a, b) => a.customerName.compareTo(b.customerName),
              );

              emit(state.copyWith(archivedCustomers: archivedCustomers));

              _emitFilteredCustomers(activeCustomers);
            },
            onError: (error) {
              if (isClosed) return;

              debugPrint('Load customers error: $error');

              emit(
                state.copyWith(
                  isLoading: false,
                  errorMessage: 'Could not load customers. Please try again.',
                ),
              );
            },
          );

      _groupsSubscription =
          TaqseetFirestoreServices.recordsStream(type: 'group').listen(
            (snapshot) {
              if (isClosed) return;

              final groups = <GroupModel>[];

              for (final document in snapshot.docs) {
                // Other is a system group. Its Firebase document ID is not
                // used as the local filter ID.
                if (document.id == 'system_other_group') continue;

                groups.add(
                  GroupModel.fromMap(
                    document.data() as Map<String, dynamic>,
                    id: document.id,
                  ),
                );
              }

              emit(state.copyWith(groups: groups));

              _emitFilteredCustomers(
                state.allCustomers,
                archivedCustomers: state.archivedCustomers,
              );
            },
            onError: (error) {
              if (isClosed) return;

              debugPrint('Load groups error: $error');
              emit(state.copyWith(groups: []));
            },
          );
    } catch (error) {
      if (isClosed) return;

      debugPrint('CustomersCubit load error: $error');

      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: 'Could not load customers. Please try again.',
        ),
      );
    }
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
    } catch (error) {
      debugPrint('Restore customer error: $error');
      rethrow;
    }
  }

  void searchCustomers(String query) {
    emit(state.copyWith(searchQuery: query));

    _emitFilteredCustomers(
      state.allCustomers,
      archivedCustomers: state.archivedCustomers,
    );
  }

  void changeFilter(int index) {
    if (index < 0 || index >= _filters.length) return;

    emit(state.copyWith(selectedFilterIndex: index));

    _emitFilteredCustomers(
      state.allCustomers,
      archivedCustomers: state.archivedCustomers,
    );
  }

  void changeGroupFilter(String groupId) {
    emit(state.copyWith(selectedGroupId: groupId));

    _emitFilteredCustomers(
      state.allCustomers,
      archivedCustomers: state.archivedCustomers,
    );
  }

  void _emitFilteredCustomers(
    List<CustomerModel> allCustomers, {
    List<CustomerModel>? archivedCustomers,
  }) {
    if (isClosed) return;

    final query = state.searchQuery.trim().toLowerCase();
    final selectedFilter = _filters[state.selectedFilterIndex];
    final filteredCustomers = <CustomerModel>[];

    for (final customer in allCustomers) {
      bool matchesGroup = true;
      final selectedGroupId = state.selectedGroupId;

      if (selectedGroupId == otherGroupFilterId) {
        bool belongsToSavedGroup = false;

        for (final group in state.groups) {
          if (customer.groupId == group.id ||
              (customer.groupId.isEmpty &&
                  customer.groupName.trim().toLowerCase() ==
                      group.groupTitle.trim().toLowerCase())) {
            belongsToSavedGroup = true;
            break;
          }
        }

        matchesGroup = !belongsToSavedGroup;
      } else if (selectedGroupId != '__all__') {
        GroupModel? selectedGroup;

        for (final group in state.groups) {
          if (group.id == selectedGroupId) {
            selectedGroup = group;
            break;
          }
        }

        if (selectedGroup != null) {
          matchesGroup =
              customer.groupId == selectedGroup.id ||
              (customer.groupId.isEmpty &&
                  customer.groupName.trim().toLowerCase() ==
                      selectedGroup.groupTitle.trim().toLowerCase());
        }
      }

      if (!matchesGroup) continue;

      final phone1 = customer.phoneNumber1.trim().isNotEmpty
          ? customer.phoneNumber1.trim()
          : customer.customerPhone.trim();

      final phone2 = customer.phoneNumber2.trim();

      final matchesSearch =
          customer.customerName.toLowerCase().contains(query) ||
          phone1.toLowerCase().contains(query) ||
          phone2.toLowerCase().contains(query) ||
          customer.address.toLowerCase().contains(query) ||
          customer.groupName.toLowerCase().contains(query);

      if (!matchesSearch) continue;

      bool matchesFilter = false;

      switch (selectedFilter) {
        case 'Paid':
          matchesFilter = customer.status.toLowerCase() == 'paid';
          break;
        case 'Unpaid':
          matchesFilter = customer.status.toLowerCase() == 'unpaid';
          break;
        case 'Due':
          matchesFilter = customer.status.toLowerCase() == 'due';
          break;
        case 'Overdue':
          matchesFilter = customer.status.toLowerCase() == 'overdue';
          break;
        default:
          matchesFilter = true;
      }

      if (matchesFilter) {
        filteredCustomers.add(customer);
      }
    }

    final sortedAllCustomers = List<CustomerModel>.from(allCustomers);
    final sortedFilteredCustomers = List<CustomerModel>.from(filteredCustomers);
    final sortedArchivedCustomers = List<CustomerModel>.from(
      archivedCustomers ?? state.archivedCustomers,
    );

    sortedAllCustomers.sort((a, b) => a.customerName.compareTo(b.customerName));

    sortedFilteredCustomers.sort(
      (a, b) => a.customerName.compareTo(b.customerName),
    );

    sortedArchivedCustomers.sort(
      (a, b) => a.customerName.compareTo(b.customerName),
    );

    emit(
      state.copyWith(
        allCustomers: sortedAllCustomers,
        customers: sortedFilteredCustomers,
        archivedCustomers: sortedArchivedCustomers,
        isLoading: false,
        errorMessage: '',
      ),
    );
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
    }

    return false;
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

  @override
  Future<void> close() async {
    await _customersSubscription?.cancel();
    await _groupsSubscription?.cancel();
    return super.close();
  }
}
