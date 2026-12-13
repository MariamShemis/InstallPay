import 'package:smart_installment_management/features/group_details/data/services/bulk_installment_payment_service.dart';

class BulkInstallmentPaymentInitial extends BulkInstallmentPaymentState {}

abstract class BulkInstallmentPaymentState {
  const BulkInstallmentPaymentState();
}

class BulkInstallmentPaymentLoading extends BulkInstallmentPaymentState {}

class BulkInstallmentPaymentReady extends BulkInstallmentPaymentState {
  final List<BulkPaymentItem> items;

  const BulkInstallmentPaymentReady(this.items);

  double get totalAmount {
    double total = 0;

    for (final item in items) {
      if (item.isSelected) {
        total += item.paymentAmount;
      }
    }

    return double.parse(total.toStringAsFixed(2));
  }

  int get selectedCount {
    int count = 0;

    for (final item in items) {
      if (item.isSelected) count++;
    }

    return count;
  }
}

class BulkInstallmentPaymentProcessing extends BulkInstallmentPaymentState {
  final List<BulkPaymentItem> items;
  final int currentIndex;
  final int totalCount;
  final int succeededCount;
  final int failedCount;

  const BulkInstallmentPaymentProcessing({
    required this.items,
    required this.currentIndex,
    required this.totalCount,
    required this.succeededCount,
    required this.failedCount,
  });
}

class BulkInstallmentPaymentCompleted extends BulkInstallmentPaymentState {
  final int succeededCount;
  final int failedCount;
  final double totalPaid;
  final List<String> failedCustomers;

  const BulkInstallmentPaymentCompleted({
    required this.succeededCount,
    required this.failedCount,
    required this.totalPaid,
    required this.failedCustomers,
  });
}

class BulkInstallmentPaymentError extends BulkInstallmentPaymentState {
  final String message;

  const BulkInstallmentPaymentError(this.message);
}

class BulkPaymentItem {
  final BulkInstallmentCandidate candidate;
  final bool isSelected;
  final double paymentAmount;

  const BulkPaymentItem({
    required this.candidate,
    this.isSelected = true,
    required this.paymentAmount,
  });

  BulkPaymentItem copyWith({bool? isSelected, double? paymentAmount}) {
    return BulkPaymentItem(
      candidate: candidate,
      isSelected: isSelected ?? this.isSelected,
      paymentAmount: paymentAmount ?? this.paymentAmount,
    );
  }
}
