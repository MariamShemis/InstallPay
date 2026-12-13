import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/data/cubit/installment_payment_state.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/installment_model.dart';

class InstallmentPaymentCubit extends Cubit<InstallmentPaymentState> {
  InstallmentPaymentCubit(this.customer)
      : super(InstallmentPaymentInitial());

  CustomerModel customer;

  static const double _epsilon = 0.001;

  double _roundAmount(double value) {
    return double.parse(value.toStringAsFixed(2));
  }

  double _getDownPaymentPaidAmount(CustomerModel customer) {
    if (!customer.isDownPaymentPaid) return 0;

    if (customer.downPaymentPaidAmount > 0) {
      return customer.downPaymentPaidAmount;
    }

    return customer.downPayment;
  }

  // Recalculate all installment amounts from their original values.
  CustomerModel _recalculateCustomer(CustomerModel updatedCustomer) {
    double downPaymentDifference = 0;

    // Only redistribute the down payment difference after it is recorded
    // as paid. An unpaid down payment remains a separate debt.
    if (updatedCustomer.isDownPaymentPaid) {
      downPaymentDifference = _roundAmount(
        updatedCustomer.downPayment -
            _getDownPaymentPaidAmount(updatedCustomer),
      );
    }

    final updatedSchedule = _rebalanceSchedule(
      updatedCustomer.schedule,
      downPaymentDifference: downPaymentDifference,
    );

    double installmentsPaid = 0;

    for (final installment in updatedSchedule) {
      installmentsPaid += installment.paidAmount;
    }

    return updatedCustomer.copyWith(
      schedule: updatedSchedule,
      paidValue: _roundAmount(installmentsPaid),
    );
  }

  // List<InstallmentModel> _rebalanceSchedule(List<InstallmentModel> originalSchedule, {double downPaymentDifference = 0,}) {
  //   final schedule = <InstallmentModel>[];
  //
  //   // Always restore the original contract amounts first.
  //   for (final installment in originalSchedule) {
  //     schedule.add(
  //       installment.copyWith(
  //         amount: installment.originalAmount,
  //       ),
  //     );
  //   }
  //
  //   if (schedule.isEmpty) {
  //     if (downPaymentDifference.abs() > _epsilon) {
  //       throw Exception(
  //         'There is no installment available to receive the amount difference.',
  //       );
  //     }
  //
  //     return schedule;
  //   }
  //
  //   final lastIndex = schedule.length - 1;
  //
  //   // Handle the down payment difference.
  //   if (downPaymentDifference > _epsilon) {
  //     // A smaller down payment moves its remaining amount
  //     // to the last installment.
  //     _addAmountToLast(schedule, downPaymentDifference);
  //   } else if (downPaymentDifference < -_epsilon) {
  //     // An extra down payment reduces the last unpaid installments.
  //     _deductFromLastInstallments(
  //       schedule,
  //       downPaymentDifference.abs(),
  //       excludedIndex: -1,
  //     );
  //   }
  //
  //   // Rule 1: Underpayment.
  //   // The selected installment becomes equal to the paid amount.
  //   // Its remaining amount moves to the last installment.
  //   for (int i = 0; i < schedule.length; i++) {
  //     final installment = schedule[i];
  //
  //     if (installment.paidAmount <= _epsilon) continue;
  //
  //     final difference = _roundAmount(
  //       installment.originalAmount - installment.paidAmount,
  //     );
  //
  //     if (difference <= _epsilon) continue;
  //
  //     // If the selected installment is already the last installment,
  //     // there is no other last installment to receive the difference.
  //     // Keep its original amount in this case.
  //     if (i == lastIndex) continue;
  //
  //     schedule[i] = installment.copyWith(
  //       amount: _roundAmount(installment.paidAmount),
  //     );
  //
  //     _addAmountToLast(
  //       schedule,
  //       difference,
  //       excludedIndex: i,
  //     );
  //   }
  //
  //   // Rule 2: Overpayment.
  //   // Deduct the excess from the last unpaid installments backwards.
  //   for (int i = 0; i < schedule.length; i++) {
  //     final installment = schedule[i];
  //
  //     if (installment.paidAmount <= _epsilon) continue;
  //
  //     final difference = _roundAmount(
  //       installment.paidAmount - installment.originalAmount,
  //     );
  //
  //     if (difference <= _epsilon) continue;
  //
  //     _deductFromLastInstallments(
  //       schedule,
  //       difference,
  //       excludedIndex: i,
  //     );
  //   }
  //
  //   // Update payment status after all amount changes.
  //   for (int i = 0; i < schedule.length; i++) {
  //     final installment = schedule[i];
  //
  //     final isPaid =
  //         installment.paidAmount > _epsilon &&
  //             installment.remainingAmount <= _epsilon;
  //
  //     schedule[i] = installment.copyWith(
  //       isPaid: isPaid,
  //       status: isPaid
  //           ? PaymentStatusHelper.paid
  //           : PaymentStatusHelper.statusForDate(
  //         installment.dueDate,
  //       ),
  //     );
  //   }
  //
  //   return schedule;
  // }

  // Add the difference to the last installment.
  void _addAmountToLast(List<InstallmentModel> schedule,
      double difference, {
        int excludedIndex = -1,
      }) {
    if (difference <= _epsilon || schedule.isEmpty) return;

    final lastIndex = schedule.length - 1;

    if (lastIndex == excludedIndex) {
      throw Exception(
        'There is no other installment to receive the remaining amount.',
      );
    }

    final lastInstallment = schedule[lastIndex];

    schedule[lastIndex] = lastInstallment.copyWith(
      amount: _roundAmount(
        lastInstallment.amount + difference,
      ),
    );
  }

  // Deduct the excess from the last installments backwards.
  // Never reduce an installment below its already paid amount.
  void _deductFromLastInstallments(List<InstallmentModel> schedule,
      double difference, {
        required int excludedIndex,
      }) {
    if (difference <= _epsilon || schedule.isEmpty) return;

    double remainingDifference = _roundAmount(difference);

    for (
    int i = schedule.length - 1;
    i >= 0 && remainingDifference > _epsilon;
    i--
    ) {
      if (i == excludedIndex) continue;

      final installment = schedule[i];

      final availableAmount = _roundAmount(
        installment.amount - installment.paidAmount,
      );

      if (availableAmount <= _epsilon) continue;

      final amountToSubtract =
      remainingDifference < availableAmount
          ? remainingDifference
          : availableAmount;

      final newAmount = _roundAmount(
        installment.amount - amountToSubtract,
      );

      schedule[i] = installment.copyWith(
        amount: newAmount < _epsilon ? 0 : newAmount,
      );

      remainingDifference = _roundAmount(
        remainingDifference - amountToSubtract,
      );
    }

    if (remainingDifference > _epsilon) {
      throw Exception(
        'The payment exceeds the remaining installment balance.',
      );
    }
  }

  Future<void> _saveCustomer(CustomerModel updatedCustomer,) async {
    updatedCustomer = _recalculateCustomer(updatedCustomer);

    updatedCustomer = PaymentStatusHelper.updateCustomer(
      updatedCustomer,
    );

    // Automatically archive completed customers.
    if (updatedCustomer.isCompleted) {
      if (!updatedCustomer.isArchived) {
        updatedCustomer = updatedCustomer.copyWith(
          isArchived: true,
          archivedAt: DateTime.now(),
          archiveReason: 'completed',
        );
      }
    } else if (updatedCustomer.archiveReason == 'completed') {
      // Restore customers that are no longer completed.
      updatedCustomer = updatedCustomer.copyWith(
        isArchived: false,
        archiveReason: '',
        clearArchivedAt: true,
      );
    }

    // Preserve manual archive.
    await TaqseetFirestoreServices.saveRecord(
      type: 'customer',
      documentId: updatedCustomer.id,
      data: updatedCustomer.toMap(),
    );

    customer = updatedCustomer;

    emit(InstallmentPaymentSuccess(updatedCustomer));
  }

  bool _exceedsCustomerBalance(double projectedTotalPaid) {
    return projectedTotalPaid - customer.sellingPrice > _epsilon;
  }

  List<InstallmentModel> _rebalanceSchedule(
      List<InstallmentModel> originalSchedule, {
        double downPaymentDifference = 0,
      }) {
    final schedule = <InstallmentModel>[];

    // Restore original contract amounts.
    for (final installment in originalSchedule) {
      schedule.add(
        installment.copyWith(
          amount: installment.originalAmount,
        ),
      );
    }

    if (schedule.isEmpty) {
      if (downPaymentDifference.abs() > _epsilon) {
        throw Exception(
          'There is no installment available to receive the amount difference.',
        );
      }

      return schedule;
    }

    final lastIndex = schedule.length - 1;

    // Handle down payment difference.
    if (downPaymentDifference > _epsilon) {
      // Smaller down payment increases the last installment.
      _addAmountToLast(
        schedule,
        downPaymentDifference,
      );
    } else if (downPaymentDifference < -_epsilon) {
      // Larger down payment reduces the last unpaid installments.
      _deductFromLastInstallments(
        schedule,
        downPaymentDifference.abs(),
        excludedIndex: -1,
      );
    }

    // Rule 1: Underpayment.
    // Move the unpaid difference to the last installment.
    for (int i = 0; i < schedule.length; i++) {
      final installment = schedule[i];

      if (installment.paidAmount <= _epsilon) continue;

      final difference = _roundAmount(
        installment.originalAmount - installment.paidAmount,
      );

      if (difference <= _epsilon) continue;

      // The last installment keeps its original amount
      // when it is partially paid.
      if (i == lastIndex) continue;

      schedule[i] = installment.copyWith(
        amount: _roundAmount(installment.paidAmount),
      );

      _addAmountToLast(
        schedule,
        difference,
        excludedIndex: i,
      );
    }

    // Rule 2: Overpayment.
    // Extra payments on earlier installments are deducted
    // from the last unpaid installments.
    for (int i = 0; i < schedule.length; i++) {
      final installment = schedule[i];

      if (installment.paidAmount <= _epsilon) continue;

      final difference = _roundAmount(
        installment.paidAmount - installment.originalAmount,
      );

      if (difference <= _epsilon) continue;

      // IMPORTANT:
      // The last installment can exceed its original amount.
      // It can receive the entire remaining customer balance.
      if (i == lastIndex) {
        schedule[i] = installment.copyWith(
          amount: _roundAmount(installment.paidAmount),
        );

        continue;
      }

      _deductFromLastInstallments(
        schedule,
        difference,
        excludedIndex: i,
      );
    }

    // Update payment status.
    for (int i = 0; i < schedule.length; i++) {
      final installment = schedule[i];

      final isPaid =
          installment.paidAmount > _epsilon &&
              installment.remainingAmount <= _epsilon;

      schedule[i] = installment.copyWith(
        isPaid: isPaid,
        status: isPaid
            ? PaymentStatusHelper.paid
            : PaymentStatusHelper.statusForDate(
          installment.dueDate,
        ),
      );
    }

    return schedule;
  }

  Future<void> confirmPayment({
    required int selectedIndex,
    required DateTime paymentDate,
    required double paidAmount,
  }) async {
    if (state is InstallmentPaymentLoading) return;

    if (customer.id.isEmpty) {
      emit(InstallmentPaymentError('Customer ID is missing.'));
      return;
    }

    if (!paidAmount.isFinite || paidAmount <= 0) {
      emit(
        InstallmentPaymentError(
          'Payment amount must be greater than zero.',
        ),
      );
      return;
    }

    if (paidAmount - customer.remainingValue > _epsilon) {
      emit(
        InstallmentPaymentError(
          'The payment cannot exceed the customer remaining balance.',
        ),
      );
      return;
    }

    emit(InstallmentPaymentLoading());

    try {
      final paymentDateString =
      DateFormat('dd/MM/yyyy').format(paymentDate);

      final hasDownPayment =
          customer.downPayment > _epsilon;

      final isDownPaymentSelected =
          hasDownPayment && selectedIndex == 0;

      CustomerModel updatedCustomer;

      if (isDownPaymentSelected) {
        if (customer.isDownPaymentPaid) {
          emit(
            InstallmentPaymentError(
              'The down payment has already been paid.',
            ),
          );
          return;
        }

        updatedCustomer = customer.copyWith(
          isDownPaymentPaid: true,
          downPaymentPaidAmount: _roundAmount(paidAmount),
          downPaymentPaidAtDate: paymentDateString,
        );
      } else {
        final scheduleIndex =
        hasDownPayment ? selectedIndex - 1 : selectedIndex;

        if (scheduleIndex < 0 ||
            scheduleIndex >= customer.schedule.length) {
          emit(
            InstallmentPaymentError('Invalid installment selected.'),
          );
          return;
        }

        final updatedSchedule =
        List<InstallmentModel>.from(customer.schedule);

        final installment = updatedSchedule[scheduleIndex];

        if (installment.isPaid ||
            installment.remainingAmount <= _epsilon) {
          emit(
            InstallmentPaymentError(
              'This installment has already been paid.',
            ),
          );
          return;
        }

        updatedSchedule[scheduleIndex] = installment.copyWith(
          paidAmount: _roundAmount(
            installment.paidAmount + paidAmount,
          ),
          paidAtDate: paymentDateString,
        );

        updatedCustomer = customer.copyWith(
          schedule: updatedSchedule,
        );
      }

      await _saveCustomer(updatedCustomer);
    } catch (error) {
      emit(
        InstallmentPaymentError(
          'Could not save the payment: $error',
        ),
      );
    }
  }

  Future<void> editPaymentAmount({
    required int selectedIndex,
    required double newAmount,
    required DateTime newPaymentDate,
  }) async {
    if (state is InstallmentPaymentLoading) return;

    if (!newAmount.isFinite || newAmount < 0) {
      emit(InstallmentPaymentError('Invalid payment amount.'));
      return;
    }

    if (customer.id.isEmpty) {
      emit(InstallmentPaymentError('Customer ID is missing.'));
      return;
    }

    emit(InstallmentPaymentLoading());

    try {
      final hasDownPayment =
          customer.downPayment > _epsilon;

      final isDownPaymentSelected =
          hasDownPayment && selectedIndex == 0;

      final paymentDateString =
      DateFormat('dd/MM/yyyy').format(newPaymentDate);

      CustomerModel updatedCustomer;

      if (isDownPaymentSelected) {
        if (!customer.isDownPaymentPaid) {
          emit(
            InstallmentPaymentError(
              'The down payment has not been paid yet.',
            ),
          );
          return;
        }

        final oldDownPaymentPaid =
        _getDownPaymentPaidAmount(customer);

        final projectedTotalPaid = _roundAmount(
          customer.totalPaid - oldDownPaymentPaid + newAmount,
        );

        if (_exceedsCustomerBalance(projectedTotalPaid)) {
          emit(
            InstallmentPaymentError(
              'The payment cannot exceed the customer selling price.',
            ),
          );
          return;
        }

        updatedCustomer = customer.copyWith(
          isDownPaymentPaid: newAmount > _epsilon,
          downPaymentPaidAmount: _roundAmount(newAmount),
          downPaymentPaidAtDate:
          newAmount > _epsilon ? paymentDateString : '',
        );
      } else {
        final scheduleIndex =
        hasDownPayment ? selectedIndex - 1 : selectedIndex;

        if (scheduleIndex < 0 ||
            scheduleIndex >= customer.schedule.length) {
          emit(
            InstallmentPaymentError('Invalid installment selected.'),
          );
          return;
        }

        final updatedSchedule =
        List<InstallmentModel>.from(customer.schedule);

        final installment = updatedSchedule[scheduleIndex];

        if (installment.paidAmount <= _epsilon) {
          emit(
            InstallmentPaymentError(
              'This installment has no recorded payment to edit.',
            ),
          );
          return;
        }

        final projectedTotalPaid = _roundAmount(
          customer.totalPaid -
              installment.paidAmount +
              newAmount,
        );

        if (_exceedsCustomerBalance(projectedTotalPaid)) {
          emit(
            InstallmentPaymentError(
              'The payment cannot exceed the customer selling price.',
            ),
          );
          return;
        }

        updatedSchedule[scheduleIndex] = installment.copyWith(
          paidAmount: _roundAmount(newAmount),
          paidAtDate:
          newAmount > _epsilon ? paymentDateString : '',
        );

        updatedCustomer = customer.copyWith(
          schedule: updatedSchedule,
        );
      }

      await _saveCustomer(updatedCustomer);
    } catch (error) {
      emit(
        InstallmentPaymentError(
          'Could not update the payment: $error',
        ),
      );
    }
  }

  Future<void> archiveCustomer() async {
    if (state is InstallmentPaymentLoading) return;

    if (customer.id.isEmpty) {
      emit(InstallmentPaymentError('Customer ID is missing.'));
      return;
    }

    emit(InstallmentPaymentLoading());

    try {
      final archivedCustomer = customer.copyWith(
        isArchived: true,
        archivedAt: DateTime.now(),
        archiveReason: 'manual',
      );

      await _saveCustomer(archivedCustomer);
    } catch (error) {
      emit(
        InstallmentPaymentError(
          'Could not archive customer: $error',
        ),
      );
    }
  }

  Future<void> refreshCustomer() async {
    if (customer.id.isEmpty) return;

    try {
      final snapshot =
      await TaqseetFirestoreServices.getRecord(
        documentId: customer.id,
      );

      if (!snapshot.exists || snapshot.data() == null) return;

      final latestCustomer = CustomerModel.fromMap(
        snapshot.data()!,
        documentId: snapshot.id,
      );

      customer = PaymentStatusHelper.updateCustomer(
        latestCustomer,
      );

      emit(
        InstallmentPaymentCustomerRefreshed(customer),
      );
    } catch (error) {
      emit(
        InstallmentPaymentError(
          'Could not refresh customer data: $error',
        ),
      );
    }
  }
}
