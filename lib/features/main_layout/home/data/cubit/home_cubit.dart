import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/firebase_auth_services.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/auth/data/model/user_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/groups/data/model/group_model.dart';
import 'package:smart_installment_management/features/main_layout/home/data/model/daily_collection_model.dart';

import 'home_state.dart';

class HomeCubit extends Cubit<HomeState> {
  HomeCubit() : super(HomeInitial());

  static const String _otherGroupId = '__other__';

  UserModel? user;

  double _mainCapital = 0;
  double _cash = 0;
  double _outMoney = 0;

  double _totalCollected = 0;
  double _totalPurchasePrices = 0;

  double _totalPayIn = 0;
  double _totalPayOut = 0;
  double _trackerBalance = 0;

  int _groupsCount = 0;
  double _monthTarget = 0;
  double _monthCollection = 0;
  double _collectionPercentage = 0;

  int _customersCount = 0;
  double _todayCollection = 0;
  int _todayCustomersCount = 0;

  List<DailyCollectionModel> _dailyCollections = [];

  List<CustomerModel> _customers = [];
  List<GroupModel> _savedGroups = [];
  List<CustomerModel> _delinquentCustomers = [];

  bool _partnersLoaded = false;
  bool _customersLoaded = false;
  bool _trackerLoaded = false;
  bool _groupsLoaded = false;

  StreamSubscription? _partnerSubscription;
  StreamSubscription? _customerSubscription;
  StreamSubscription? _trackerSubscription;
  StreamSubscription? _groupsSubscription;
  int _delinquentCustomersCount = 0;

  Future<void> loadUser() async {
    if (isClosed) return;

    emit(HomeLoading());

    try {
      await _partnerSubscription?.cancel();
      await _customerSubscription?.cancel();
      await _trackerSubscription?.cancel();
      await _groupsSubscription?.cancel();

      _resetFinancialData();

      final currentUser = await FirebaseAuthServices.getCurrentUser();

      if (isClosed) return;

      if (currentUser == null) {
        user = null;
        emit(HomeError('User data not found.'));
        return;
      }

      user = currentUser;

      _listenToPartners();
      _listenToCustomers();
      _listenToTracker();
      _listenToGroups();
    } catch (error) {
      if (!isClosed) {
        emit(HomeError('Unable to load user data.'));
      }
    }
  }

  void _resetFinancialData() {
    _mainCapital = 0;
    _cash = 0;
    _outMoney = 0;

    _totalCollected = 0;
    _totalPurchasePrices = 0;

    _totalPayIn = 0;
    _totalPayOut = 0;
    _trackerBalance = 0;

    _groupsCount = 0;
    _monthTarget = 0;
    _monthCollection = 0;
    _collectionPercentage = 0;

    _customersCount = 0;
    _delinquentCustomersCount = 0;
    _todayCollection = 0;
    _todayCustomersCount = 0;
    _dailyCollections = [];

    _customers = [];
    _savedGroups = [];
    _delinquentCustomers = [];

    _partnersLoaded = false;
    _customersLoaded = false;
    _trackerLoaded = false;
    _groupsLoaded = false;
  }

  double _readAmount(dynamic value) {
    if (value is num) return value.toDouble();

    if (value is String) {
      return double.tryParse(value) ?? 0;
    }

    return 0;
  }

  String _monthKey(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}';
  }

  String _dateKey(DateTime date) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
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

  void _listenToPartners() {
    _partnerSubscription =
        TaqseetFirestoreServices.recordsStream(type: 'partner').listen(
          (snapshot) {
            double totalMainCapital = 0;

            for (final document in snapshot.docs) {
              totalMainCapital += _readAmount(document.data()['mainCapital']);
            }

            _mainCapital = totalMainCapital;
            _partnersLoaded = true;

            _recalculateFinancials();
          },
          onError: (error) {
            _handleStreamError();
          },
        );
  }

  void _listenToCustomers() {
    _customerSubscription =
        TaqseetFirestoreServices.recordsStream(type: 'customer').listen(
          (snapshot) {
            double totalCollected = 0;
            double totalPurchasePrices = 0;
            double totalRemaining = 0;

            final customers = <CustomerModel>[];
            final delinquentCustomers = <CustomerModel>[];

            for (final document in snapshot.docs) {
              final customer = CustomerModel.fromMap(
                document.data(),
                documentId: document.id,
              );

              final updatedCustomer = PaymentStatusHelper.updateCustomer(
                customer,
              );

              customers.add(updatedCustomer);

              if (updatedCustomer.status.toLowerCase() ==
                  PaymentStatusHelper.overdue) {
                delinquentCustomers.add(updatedCustomer);
              }

              totalCollected += customer.totalPaid;
              totalPurchasePrices += customer.purchasePrice;
              totalRemaining += customer.remainingValue;
            }

            _customers = customers;
            _delinquentCustomers = delinquentCustomers;

            _totalCollected = totalCollected;
            _totalPurchasePrices = totalPurchasePrices;
            _outMoney = totalRemaining;

            _customersCount = customers.length;
            _delinquentCustomersCount = delinquentCustomers.length;

            _calculateDailyCollections();

            _customersLoaded = true;

            _recalculateFinancials();
            _recalculateGroups();
          },
          onError: (error) {
            _handleStreamError();
          },
        );
  }

  void _calculateDailyCollections() {
    final Map<String, double> amounts = {};
    final Map<String, Set<String>> customerIds = {};
    final Map<String, List<String>> customerNames = {};

    void addCollection({
      required CustomerModel customer,
      required double amount,
      required String paymentDate,
    }) {
      if (amount <= 0 || paymentDate.trim().isEmpty) return;

      final parsedDate = _parseDate(paymentDate);
      if (parsedDate == null) return;

      final key = _dateKey(parsedDate);

      amounts[key] = (amounts[key] ?? 0) + amount;

      customerIds.putIfAbsent(key, () => <String>{});
      customerIds[key]!.add(
        customer.id.isNotEmpty ? customer.id : customer.customerPhone,
      );

      customerNames.putIfAbsent(key, () => <String>[]);

      if (!customerNames[key]!.contains(customer.customerName)) {
        customerNames[key]!.add(customer.customerName);
      }
    }

    for (final customer in _customers) {
      // Down payment
      if (customer.isDownPaymentPaid) {
        addCollection(
          customer: customer,
          amount: customer.downPaymentPaidAmount,
          paymentDate: customer.downPaymentPaidAtDate,
        );
      }

      // Regular installments
      for (final installment in customer.schedule) {
        addCollection(
          customer: customer,
          amount: installment.paidAmount,
          paymentDate: installment.paidAtDate,
        );
      }
    }

    final collections = <DailyCollectionModel>[];

    for (final key in amounts.keys) {
      collections.add(
        DailyCollectionModel(
          dateKey: key,
          amount: amounts[key] ?? 0,
          customersCount: customerIds[key]?.length ?? 0,
          customerNames: customerNames[key] ?? [],
        ),
      );
    }

    collections.sort((a, b) => b.date.compareTo(a.date));
    _dailyCollections = collections;
    final todayKey = _dateKey(DateTime.now());
    _todayCollection = amounts[todayKey] ?? 0;
    _todayCustomersCount = customerIds[todayKey]?.length ?? 0;
  }

  void _listenToTracker() {
    _trackerSubscription =
        TaqseetFirestoreServices.recordsStream(type: 'tracker').listen(
          (snapshot) {
            double totalPayIn = 0;
            double totalPayOut = 0;

            for (final document in snapshot.docs) {
              final data = document.data();

              totalPayIn += _readAmount(data['incomeAmount']);
              totalPayOut += _readAmount(data['expenseAmount']);
            }

            _totalPayIn = totalPayIn;
            _totalPayOut = totalPayOut;
            _trackerBalance = _totalPayIn - _totalPayOut;

            _trackerLoaded = true;

            _recalculateFinancials();
          },
          onError: (error) {
            _handleStreamError();
          },
        );
  }

  void _listenToGroups() {
    _groupsSubscription = TaqseetFirestoreServices.recordsStream(type: 'group')
        .listen(
          (snapshot) {
            _savedGroups = [];

            for (final document in snapshot.docs) {
              if (document.id == _otherGroupId) continue;

              _savedGroups.add(
                GroupModel.fromMap(document.data(), id: document.id),
              );
            }

            _groupsLoaded = true;

            _recalculateGroups();
          },
          onError: (error) {
            _handleStreamError();
          },
        );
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

  void _recalculateGroups() {
    if (isClosed || !_groupsLoaded || !_customersLoaded) {
      return;
    }

    final currentMonthKey = _monthKey(DateTime.now());

    double totalTarget = 0;
    double totalCollection = 0;

    for (final group in _savedGroups) {
      final groupCustomers = <CustomerModel>[];

      for (final customer in _customers) {
        if (_belongsToGroup(customer, group)) {
          groupCustomers.add(customer);
        }
      }

      final stats = _calculateMonthlyStats(groupCustomers, currentMonthKey);

      totalTarget += stats['target'] ?? 0;
      totalCollection += stats['collection'] ?? 0;
    }

    final otherCustomers = <CustomerModel>[];

    for (final customer in _customers) {
      if (!_belongsToAnySavedGroup(customer)) {
        otherCustomers.add(customer);
      }
    }

    int groupsCount = _savedGroups.length;

    if (otherCustomers.isNotEmpty) {
      final otherStats = _calculateMonthlyStats(
        otherCustomers,
        currentMonthKey,
      );

      totalTarget += otherStats['target'] ?? 0;
      totalCollection += otherStats['collection'] ?? 0;

      groupsCount++;
    }

    _groupsCount = groupsCount;
    _monthTarget = totalTarget;
    _monthCollection = totalCollection;

    _collectionPercentage = _monthTarget <= 0
        ? 0
        : (_monthCollection / _monthTarget) * 100;

    _emitHomeSuccess();
  }

  void _recalculateFinancials() {
    _cash = _mainCapital + _totalCollected - _totalPurchasePrices;

    _emitHomeSuccess();
  }

  void _emitHomeSuccess() {
    final currentUser = user;

    if (isClosed || currentUser == null) return;

    if (!_partnersLoaded ||
        !_customersLoaded ||
        !_trackerLoaded ||
        !_groupsLoaded) {
      return;
    }

    final newCapital = _outMoney + _cash + _trackerBalance;

    emit(
      HomeSuccess(
        currentUser,
        cashPartner: _cash,
        outMoney: _outMoney,
        trackerBalance: _trackerBalance,
        newCapital: newCapital,
        groupsCount: _groupsCount,
        monthTarget: _monthTarget,
        monthCollection: _monthCollection,
        collectionPercentage: _collectionPercentage,
        customersCount: _customersCount,
        todayCollection: _todayCollection,
        todayCustomersCount: _todayCustomersCount,
        dailyCollections: _dailyCollections,
        delinquentCustomersCount: _delinquentCustomersCount,
        delinquentCustomers: _delinquentCustomers,
      ),
    );
  }

  void _handleStreamError() {
    if (isClosed) return;

    if (!_partnersLoaded ||
        !_customersLoaded ||
        !_trackerLoaded ||
        !_groupsLoaded) {
      emit(HomeError('Unable to load financial data. Please try again.'));
    }
  }

  Future<void> refreshUser() async {
    await loadUser();
  }

  @override
  Future<void> close() async {
    await _partnerSubscription?.cancel();
    await _customerSubscription?.cancel();
    await _trackerSubscription?.cancel();
    await _groupsSubscription?.cancel();

    return super.close();
  }
}
