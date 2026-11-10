import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/data/cubit/installment_payment_state.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/installment_model.dart';

class InstallmentPaymentCubit extends Cubit<InstallmentPaymentState> {
  InstallmentPaymentCubit(this.customer) : super(InstallmentPaymentInitial());

  CustomerModel customer;

  static const double _epsilon = 0.001;

  Future<void> _saveCustomer(CustomerModel updatedCustomer) async {
    updatedCustomer = _recalculateCustomer(updatedCustomer);

    if (updatedCustomer.isCompleted) {
      if (!updatedCustomer.isArchived) {
        updatedCustomer = updatedCustomer.copyWith(
          isArchived: true,
          archivedAt: DateTime.now(),
          archiveReason: 'completed',
        );
      }
    } else if (updatedCustomer.archiveReason == 'completed') {
      updatedCustomer = updatedCustomer.copyWith(
        isArchived: false,
        archiveReason: '',
        clearArchivedAt: true,
      );
    }

    await TaqseetFirestoreServices.saveRecord(
      type: 'customer',
      documentId: updatedCustomer.id,
      data: updatedCustomer.toMap(),
    );

    customer = updatedCustomer;
    emit(InstallmentPaymentSuccess(updatedCustomer));
  }

  CustomerModel _recalculateCustomer(CustomerModel updatedCustomer) {
    final schedule = _rebalanceSchedule(
      updatedCustomer.schedule,
      downPaymentDifference: updatedCustomer.isDownPaymentPaid
          ? updatedCustomer.downPayment -
                _getDownPaymentPaidAmount(updatedCustomer)
          : 0,
    );

    // paidValue contains installments only.
    // The down payment is added separately by CustomerModel.totalPaid.
    double installmentsPaid = 0;

    for (final installment in schedule) {
      installmentsPaid += installment.paidAmount;
    }

    return updatedCustomer.copyWith(
      schedule: schedule,
      paidValue: installmentsPaid,
    );
  }

  double _getDownPaymentPaidAmount(CustomerModel customer) {
    if (!customer.isDownPaymentPaid) return 0;

    if (customer.downPaymentPaidAmount > 0) {
      return customer.downPaymentPaidAmount;
    }

    return customer.downPayment;
  }

  List<InstallmentModel> _rebalanceSchedule(
    List<InstallmentModel> originalSchedule, {
    double downPaymentDifference = 0,
  }) {
    final updatedSchedule = <InstallmentModel>[];

    // Restore every installment to its original amount first.
    for (final installment in originalSchedule) {
      updatedSchedule.add(
        installment.copyWith(amount: installment.originalAmount),
      );
    }

    // Apply the down payment difference to the schedule.
    if (downPaymentDifference.abs() > _epsilon) {
      _distributeDifference(
        updatedSchedule,
        downPaymentDifference,
        excludedIndex: -1,
      );
    }

    // Apply every recorded installment payment difference.
    for (int i = 0; i < updatedSchedule.length; i++) {
      final installment = updatedSchedule[i];

      if (installment.paidAmount <= _epsilon) continue;

      final difference = installment.originalAmount - installment.paidAmount;

      if (difference.abs() <= _epsilon) continue;

      if (difference > 0) {
        // Underpayment:
        // Reduce the selected installment and add the difference
        // to the last installment.
        final newAmount = installment.amount - difference;

        updatedSchedule[i] = installment.copyWith(
          amount: newAmount < installment.paidAmount
              ? installment.paidAmount
              : newAmount,
        );
      }

      // Overpayment:
      // Reduce the last installment, then the one before it.
      //
      // Underpayment:
      // Add the remaining amount to the last installment.
      _distributeDifference(updatedSchedule, difference, excludedIndex: i);
    }

    // Recalculate installment payment statuses.
    for (int i = 0; i < updatedSchedule.length; i++) {
      final installment = updatedSchedule[i];

      final isPaid =
          installment.paidAmount > _epsilon &&
          installment.remainingAmount <= _epsilon;

      updatedSchedule[i] = installment.copyWith(
        isPaid: isPaid,
        status: isPaid
            ? PaymentStatusHelper.paid
            : PaymentStatusHelper.statusForDate(installment.dueDate),
      );
    }

    return updatedSchedule;
  }

  void _distributeDifference(
    List<InstallmentModel> schedule,
    double difference, {
    required int excludedIndex,
  }) {
    if (difference.abs() <= _epsilon || schedule.isEmpty) return;

    if (difference > 0) {
      // Add the unpaid difference to the last available installment.
      for (int i = schedule.length - 1; i >= 0; i--) {
        if (i == excludedIndex) continue;

        final installment = schedule[i];

        schedule[i] = installment.copyWith(
          amount: installment.amount + difference,
        );

        return;
      }

      return;
    }

    // Subtract the overpayment from the end of the schedule.
    double remainingDifference = difference.abs();

    for (int i = schedule.length - 1; i >= 0; i--) {
      if (i == excludedIndex) continue;

      final installment = schedule[i];

      final availableAmount = installment.amount - installment.paidAmount;

      if (availableAmount <= _epsilon) continue;

      double amountToSubtract = remainingDifference;

      if (amountToSubtract > availableAmount) {
        amountToSubtract = availableAmount;
      }

      final newAmount = installment.amount - amountToSubtract;

      schedule[i] = installment.copyWith(
        amount: newAmount < _epsilon ? 0 : newAmount,
      );

      remainingDifference -= amountToSubtract;

      if (remainingDifference <= _epsilon) return;
    }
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
        InstallmentPaymentError('Payment amount must be greater than zero.'),
      );
      return;
    }

    emit(InstallmentPaymentLoading());

    try {
      final paymentDateString = DateFormat('dd/MM/yyyy').format(paymentDate);

      final hasDownPayment = customer.downPayment > 0;
      final isDownPaymentSelected = hasDownPayment && selectedIndex == 0;

      CustomerModel updatedCustomer;

      if (isDownPaymentSelected) {
        if (customer.isDownPaymentPaid) {
          emit(
            InstallmentPaymentError('The down payment has already been paid.'),
          );
          return;
        }

        updatedCustomer = customer.copyWith(
          isDownPaymentPaid: true,
          downPaymentPaidAmount: paidAmount,
          downPaymentPaidAtDate: paymentDateString,
        );
      } else {
        final scheduleIndex = hasDownPayment
            ? selectedIndex - 1
            : selectedIndex;

        if (scheduleIndex < 0 || scheduleIndex >= customer.schedule.length) {
          emit(InstallmentPaymentError('Invalid installment selected.'));
          return;
        }

        final updatedSchedule = List<InstallmentModel>.from(customer.schedule);

        final installment = updatedSchedule[scheduleIndex];

        if (installment.isPaid ||
            installment.remainingAmount <= _epsilon ||
            installment.amount <= _epsilon) {
          emit(
            InstallmentPaymentError(
              'This installment cannot receive another payment.',
            ),
          );
          return;
        }

        final totalPaid = installment.paidAmount + paidAmount;

        updatedSchedule[scheduleIndex] = installment.copyWith(
          paidAmount: totalPaid,
          isPaid: true,
          paidAtDate: paymentDateString,
          status: PaymentStatusHelper.paid,
        );

        updatedCustomer = customer.copyWith(schedule: updatedSchedule);
      }

      await _saveCustomer(updatedCustomer);
    } catch (error) {
      emit(InstallmentPaymentError('Could not save the payment: $error'));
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
      final hasDownPayment = customer.downPayment > 0;

      final isDownPaymentSelected = hasDownPayment && selectedIndex == 0;

      final paymentDateString = DateFormat('dd/MM/yyyy').format(newPaymentDate);

      CustomerModel updatedCustomer;

      if (isDownPaymentSelected) {
        if (!customer.isDownPaymentPaid) {
          emit(
            InstallmentPaymentError('The down payment has not been paid yet.'),
          );
          return;
        }

        updatedCustomer = customer.copyWith(
          isDownPaymentPaid: newAmount > 0,
          downPaymentPaidAmount: newAmount,
          downPaymentPaidAtDate: newAmount > 0 ? paymentDateString : '',
        );
      } else {
        final scheduleIndex = hasDownPayment
            ? selectedIndex - 1
            : selectedIndex;

        if (scheduleIndex < 0 || scheduleIndex >= customer.schedule.length) {
          emit(InstallmentPaymentError('Invalid installment selected.'));
          return;
        }

        final updatedSchedule = List<InstallmentModel>.from(customer.schedule);

        final installment = updatedSchedule[scheduleIndex];

        if (installment.paidAmount <= _epsilon) {
          emit(
            InstallmentPaymentError(
              'This installment has no recorded payment to edit.',
            ),
          );
          return;
        }

        updatedSchedule[scheduleIndex] = installment.copyWith(
          paidAmount: newAmount,
          isPaid: newAmount > 0,
          paidAtDate: newAmount > 0 ? paymentDateString : '',
          status: newAmount > 0
              ? PaymentStatusHelper.paid
              : PaymentStatusHelper.statusForDate(installment.dueDate),
        );

        updatedCustomer = customer.copyWith(schedule: updatedSchedule);
      }

      await _saveCustomer(updatedCustomer);
    } catch (error) {
      emit(InstallmentPaymentError('Could not update the payment: $error'));
    }
  }

  Future<void> refreshCustomer() async {
    if (customer.id.isEmpty) return;

    try {
      final snapshot = await TaqseetFirestoreServices.getRecord(
        documentId: customer.id,
      );

      if (!snapshot.exists || snapshot.data() == null) return;

      final latestCustomer = CustomerModel.fromMap(
        snapshot.data()!,
        documentId: snapshot.id,
      );

      customer = PaymentStatusHelper.updateCustomer(latestCustomer);

      emit(InstallmentPaymentCustomerRefreshed(customer));
    } catch (error) {
      emit(InstallmentPaymentError('Could not refresh customer data: $error'));
    }
  }
}
