import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/features/group_details/data/cubit/bulk_installment_payment_state.dart';
import 'package:smart_installment_management/features/group_details/data/services/bulk_installment_payment_service.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/data/cubit/installment_payment_cubit.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/data/cubit/installment_payment_state.dart';

class BulkInstallmentPaymentCubit extends Cubit<BulkInstallmentPaymentState> {
  BulkInstallmentPaymentCubit({
    required List<BulkInstallmentCandidate> candidates,
  }) : super(BulkInstallmentPaymentInitial()) {
    _items = candidates.map((candidate) {
      return BulkPaymentItem(
        candidate: candidate,
        paymentAmount: candidate.remainingAmount,
      );
    }).toList();

    _sortItems();
    emit(BulkInstallmentPaymentReady(List.unmodifiable(_items)));
  }

  static const double _epsilon = 0.001;

  List<BulkPaymentItem> _items = [];

  List<BulkPaymentItem> get items => List.unmodifiable(_items);

  double _roundAmount(double value) {
    return double.parse(value.toStringAsFixed(2));
  }

  String _normalizeName(String value) {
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
      0x0627: 1,
      0x0628: 2,
      0x062A: 3,
      0x062B: 4,
      0x062C: 5,
      0x062D: 6,
      0x062E: 7,
      0x062F: 8,
      0x0630: 9,
      0x0631: 10,
      0x0632: 11,
      0x0633: 12,
      0x0634: 13,
      0x0635: 14,
      0x0636: 15,
      0x0637: 16,
      0x0638: 17,
      0x0639: 18,
      0x063A: 19,
      0x0641: 20,
      0x0642: 21,
      0x0643: 22,
      0x0644: 23,
      0x0645: 24,
      0x0646: 25,
      0x0647: 26,
      0x0648: 27,
      0x064A: 28,
    };

    if (rune >= 0x0030 && rune <= 0x0039) {
      return rune - 0x0030;
    }

    if (arabicOrder.containsKey(rune)) {
      return 100 + arabicOrder[rune]!;
    }

    if (rune >= 0x0061 && rune <= 0x007A) {
      return 200 + rune - 0x0061;
    }

    return 1000 + rune;
  }

  int _compareNames(String first, String second) {
    final firstRunes = _normalizeName(first).runes.toList();
    final secondRunes = _normalizeName(second).runes.toList();

    final minLength = firstRunes.length < secondRunes.length
        ? firstRunes.length
        : secondRunes.length;

    for (int i = 0; i < minLength; i++) {
      final comparison = _letterOrder(
        firstRunes[i],
      ).compareTo(_letterOrder(secondRunes[i]));

      if (comparison != 0) return comparison;
    }

    return firstRunes.length.compareTo(secondRunes.length);
  }

  void _sortItems() {
    _items.sort((first, second) {
      final dateComparison = first.candidate.dueDate.compareTo(
        second.candidate.dueDate,
      );

      if (dateComparison != 0) return dateComparison;

      final nameComparison = _compareNames(
        first.candidate.customer.customerName,
        second.candidate.customer.customerName,
      );

      if (nameComparison != 0) return nameComparison;

      return first.candidate.installmentIndex.compareTo(
        second.candidate.installmentIndex,
      );
    });
  }

  void _emitReady() {
    emit(BulkInstallmentPaymentReady(List.unmodifiable(_items)));
  }

  void toggleCustomer({
    required String customerId,
    required int installmentIndex,
    required bool selected,
  }) {
    final index = _items.indexWhere((item) {
      return item.candidate.customer.id == customerId &&
          item.candidate.installmentIndex == installmentIndex;
    });

    if (index == -1) return;

    _items[index] = _items[index].copyWith(isSelected: selected);

    _emitReady();
  }

  void updatePaymentAmount({
    required String customerId,
    required int installmentIndex,
    required double amount,
  }) {
    if (!amount.isFinite || amount <= 0) return;

    final index = _items.indexWhere((item) {
      return item.candidate.customer.id == customerId &&
          item.candidate.installmentIndex == installmentIndex;
    });

    if (index == -1) return;

    final item = _items[index];
    final maximumAmount = item.candidate.remainingAmount;

    if (amount - maximumAmount > _epsilon) return;

    _items[index] = item.copyWith(paymentAmount: _roundAmount(amount));

    _emitReady();
  }

  Future<void> processPayments({required DateTime paymentDate}) async {
    if (state is BulkInstallmentPaymentProcessing) return;

    final selectedItems = _items.where((item) {
      return item.isSelected;
    }).toList();

    if (selectedItems.isEmpty) {
      emit(
        const BulkInstallmentPaymentError(
          'Please select at least one customer.',
        ),
      );
      return;
    }

    for (final item in selectedItems) {
      if (!item.paymentAmount.isFinite ||
          item.paymentAmount <= 0 ||
          item.paymentAmount - item.candidate.remainingAmount > _epsilon) {
        emit(
          const BulkInstallmentPaymentError(
            'One or more payment amounts are invalid.',
          ),
        );
        return;
      }
    }

    int succeededCount = 0;
    int failedCount = 0;
    double totalPaid = 0;

    final failedCustomers = <String>[];

    final paymentCubits = <String, InstallmentPaymentCubit>{};

    try {
      for (int i = 0; i < selectedItems.length; i++) {
        final item = selectedItems[i];
        final customer = item.candidate.customer;
        final customerId = customer.id;

        emit(
          BulkInstallmentPaymentProcessing(
            items: List.unmodifiable(_items),
            currentIndex: i + 1,
            totalCount: selectedItems.length,
            succeededCount: succeededCount,
            failedCount: failedCount,
          ),
        );

        final paymentCubit = paymentCubits.putIfAbsent(
          customerId,
          () => InstallmentPaymentCubit(customer),
        );

        try {
          final hasDownPayment = paymentCubit.customer.downPayment > _epsilon;

          final selectedIndex = item.candidate.isDownPayment
              ? 0
              : item.candidate.installmentIndex + (hasDownPayment ? 1 : 0);

          await paymentCubit.confirmPayment(
            selectedIndex: selectedIndex,
            paymentDate: paymentDate,
            paidAmount: item.paymentAmount,
          );

          if (paymentCubit.state is InstallmentPaymentSuccess) {
            succeededCount++;
            totalPaid += item.paymentAmount;
          } else {
            failedCount++;

            if (!failedCustomers.contains(customer.customerName)) {
              failedCustomers.add(customer.customerName);
            }
          }
        } catch (_) {
          failedCount++;

          if (!failedCustomers.contains(customer.customerName)) {
            failedCustomers.add(customer.customerName);
          }
        }
      }
    } finally {
      for (final paymentCubit in paymentCubits.values) {
        await paymentCubit.close();
      }
    }

    emit(
      BulkInstallmentPaymentCompleted(
        succeededCount: succeededCount,
        failedCount: failedCount,
        totalPaid: _roundAmount(totalPaid),
        failedCustomers: List.unmodifiable(failedCustomers),
      ),
    );
  }
}
