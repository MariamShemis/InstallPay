import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/services/cloudinary_services.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/add_customer/data/cubit/add_customer_state.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/installment_model.dart';

class AddCustomerCubit extends Cubit<AddCustomerState> {
  AddCustomerCubit() : super(AddCustomerInitial());

  static const String _otherGroupId = '__other__';
  static const String _otherGroupName = 'Other';
  static const double _tolerance = 0.01;

  double calculateDebt(double sellingPrice, double downPayment) {
    return (sellingPrice - downPayment).clamp(0.0, double.infinity).toDouble();
  }

  int calculateInstallmentsCount({
    required double debt,
    required double installmentAmount,
  }) {
    if (debt <= 0 || installmentAmount <= 0) {
      return 0;
    }

    return (debt / installmentAmount).ceil();
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '${date.year}-$month-$day';
  }

  DateTime _addMonthsClamped(DateTime date, int months) {
    final firstDay = DateTime(date.year, date.month + months, 1);

    final lastDay = DateTime(firstDay.year, firstDay.month + 1, 0).day;

    final day = date.day > lastDay ? lastDay : date.day;

    return DateTime(firstDay.year, firstDay.month, day);
  }

  DateTime? _parseDate(String value) {
    return PaymentStatusHelper.parseDate(value);
  }

  bool _sameDate(String first, String second) {
    final firstDate = _parseDate(first);
    final secondDate = _parseDate(second);

    if (firstDate == null || secondDate == null) {
      return first.trim() == second.trim();
    }

    return firstDate.year == secondDate.year &&
        firstDate.month == secondDate.month &&
        firstDate.day == secondDate.day;
  }

  DateTime _getDueDate({
    required DateTime startDate,
    required int index,
    required String installmentType,
  }) {
    if (installmentType == 'Weekly') {
      return startDate.add(Duration(days: 7 * index));
    }

    if (installmentType == 'Yearly') {
      return _addMonthsClamped(startDate, 12 * index);
    }

    return _addMonthsClamped(startDate, index);
  }

  List<InstallmentModel> _createSchedule({
    required double debt,
    required double installmentAmount,
    required String firstDate,
    required String installmentType,
  }) {
    final schedule = <InstallmentModel>[];

    final startDate = _parseDate(firstDate);

    if (startDate == null || debt <= 0 || installmentAmount <= 0) {
      return schedule;
    }

    final count = calculateInstallmentsCount(
      debt: debt,
      installmentAmount: installmentAmount,
    );

    double remainingDebt = debt;

    for (int i = 0; i < count; i++) {
      if (remainingDebt <= _tolerance) break;

      final amount = remainingDebt < installmentAmount
          ? remainingDebt
          : installmentAmount;

      final dueDate = _getDueDate(
        startDate: startDate,
        index: i,
        installmentType: installmentType,
      );

      final formattedDate = _formatDate(dueDate);
      final formattedAmount = double.parse(amount.toStringAsFixed(2));

      schedule.add(
        InstallmentModel(
          installmentNumber: i + 1,
          dueDate: formattedDate,
          amount: formattedAmount,
          originalAmount: formattedAmount,
          paidAmount: 0,
          isPaid: false,
          paidAtDate: '',
          status: PaymentStatusHelper.statusForDate(formattedDate),
        ),
      );

      remainingDebt = double.parse((remainingDebt - amount).toStringAsFixed(2));
    }

    return schedule;
  }

  // Checks whether the installment settings actually changed.
  // Editing the customer's name or phone must not rebuild the schedule.
  bool _hasScheduleSettingsChanged({
    required CustomerModel customer,
    required double debt,
  }) {
    if (customer.schedule.isEmpty) {
      return debt > _tolerance;
    }

    final schedule = customer.schedule;

    double oldPlannedDebt = 0;

    for (final installment in schedule) {
      oldPlannedDebt += installment.originalAmount;
    }

    if ((oldPlannedDebt - debt).abs() > _tolerance) {
      return true;
    }

    if (!_sameDate(schedule.first.dueDate, customer.firstInstallmentDate)) {
      return true;
    }

    final expectedFirstAmount = debt < customer.installmentAmount
        ? debt
        : customer.installmentAmount;

    if ((schedule.first.originalAmount - expectedFirstAmount).abs() >
        _tolerance) {
      return true;
    }

    if (_isFrequencyChanged(
      schedule: schedule,
      installmentType: customer.installmentType,
    )) {
      return true;
    }

    return false;
  }

  bool _isFrequencyChanged({
    required List<InstallmentModel> schedule,
    required String installmentType,
  }) {
    if (schedule.length < 2) return false;

    final startDate = _parseDate(schedule.first.dueDate);

    if (startDate == null) return false;

    for (int i = 1; i < schedule.length; i++) {
      final expectedDate = _getDueDate(
        startDate: startDate,
        index: i,
        installmentType: installmentType,
      );

      final actualDate = _parseDate(schedule[i].dueDate);

      if (actualDate == null ||
          actualDate.year != expectedDate.year ||
          actualDate.month != expectedDate.month ||
          actualDate.day != expectedDate.day) {
        return true;
      }
    }

    return false;
  }

  List<InstallmentModel> _updateExistingSchedule({
    required CustomerModel customer,
    required double debt,
  }) {
    final oldSchedule = customer.schedule;
    final startDate = _parseDate(customer.firstInstallmentDate);

    if (startDate == null) {
      throw Exception('Please select a valid first installment date.');
    }

    final paidInstallments = <InstallmentModel>[];

    double preservedScheduledAmount = 0;
    int lastInstallmentNumber = 0;

    for (final installment in oldSchedule) {
      final hasPayment =
          installment.paidAmount > _tolerance || installment.isPaid;

      if (!hasPayment) continue;

      final installmentNumber = installment.installmentNumber;

      final updatedDueDate = _formatDate(
        _getDueDate(
          startDate: startDate,
          index: installmentNumber - 1,
          installmentType: customer.installmentType,
        ),
      );

      paidInstallments.add(installment.copyWith(dueDate: updatedDueDate));

      preservedScheduledAmount += installment.amount;

      if (installmentNumber > lastInstallmentNumber) {
        lastInstallmentNumber = installmentNumber;
      }
    }

    if (paidInstallments.length > 1) {
      paidInstallments.sort(
        (first, second) =>
            first.installmentNumber.compareTo(second.installmentNumber),
      );
    }

    final remainingDebt = debt - preservedScheduledAmount;

    if (remainingDebt < -_tolerance) {
      throw Exception(
        'The new debt is less than the value of installments that already have payment records.',
      );
    }

    final safeRemainingDebt = remainingDebt <= _tolerance
        ? 0.0
        : double.parse(remainingDebt.toStringAsFixed(2));

    final updatedSchedule = <InstallmentModel>[];
    updatedSchedule.addAll(paidInstallments);

    if (safeRemainingDebt <= _tolerance) {
      return updatedSchedule;
    }

    if (customer.installmentAmount <= 0) {
      throw Exception('Please enter a valid installment amount.');
    }

    final nextInstallmentNumber = lastInstallmentNumber + 1;

    final newInstallments = _createSchedule(
      debt: safeRemainingDebt,
      installmentAmount: customer.installmentAmount,
      firstDate: _formatDate(
        _getDueDate(
          startDate: startDate,
          index: lastInstallmentNumber,
          installmentType: customer.installmentType,
        ),
      ),
      installmentType: customer.installmentType,
    );

    for (int i = 0; i < newInstallments.length; i++) {
      final installment = newInstallments[i];

      final installmentNumber = nextInstallmentNumber + i;

      final dueDate = _formatDate(
        _getDueDate(
          startDate: startDate,
          index: installmentNumber - 1,
          installmentType: customer.installmentType,
        ),
      );

      updatedSchedule.add(
        installment.copyWith(
          installmentNumber: installmentNumber,
          dueDate: dueDate,
        ),
      );
    }

    updatedSchedule.sort(
      (first, second) =>
          first.installmentNumber.compareTo(second.installmentNumber),
    );

    return updatedSchedule;
  }

  CustomerModel _prepareGroupData(CustomerModel customer) {
    final currentGroupId = customer.groupId.trim();
    final currentGroupName = customer.groupName.trim();

    final isOtherGroup =
        currentGroupId == _otherGroupId ||
        (currentGroupId.isEmpty &&
            (currentGroupName.isEmpty ||
                currentGroupName.toLowerCase() == 'other'));

    if (!isOtherGroup) {
      return customer;
    }

    return customer.copyWith(
      groupId: _otherGroupId,
      groupName: _otherGroupName,
    );
  }

  Future<void> addCustomer({
    required CustomerModel customer,
    File? image,
  }) async {
    if (state is AddCustomerLoading) return;

    emit(AddCustomerLoading());

    try {
      if (customer.customerName.trim().isEmpty) {
        throw Exception('Please enter the customer name.');
      }

      if (customer.sellingPrice <= 0) {
        throw Exception('Selling price must be greater than zero.');
      }

      if (customer.purchasePrice < 0 || customer.downPayment < 0) {
        throw Exception('Prices cannot be negative.');
      }

      if (customer.downPayment > customer.sellingPrice) {
        throw Exception('Down payment cannot exceed selling price.');
      }

      final bool isEditing = customer.id.isNotEmpty;

      final debt = calculateDebt(customer.sellingPrice, customer.downPayment);

      if (debt > _tolerance && customer.installmentAmount <= 0) {
        throw Exception('Please enter a valid installment amount.');
      }

      if (debt > _tolerance &&
          _parseDate(customer.firstInstallmentDate) == null) {
        throw Exception('Please select a valid first installment date.');
      }

      // String imageUrl = customer.imageUrl;
      //
      // if (image != null) {
      //   imageUrl = await CloudinaryServices.uploadImage(image);
      // }
      String imageUrl = customer.imageUrl;

      if (image != null) {
        imageUrl = await LocalImageService.saveImageLocally(image);
      }

      List<InstallmentModel> schedule;

      if (!isEditing) {
        schedule = debt > _tolerance
            ? _createSchedule(
                debt: debt,
                installmentAmount: customer.installmentAmount,
                firstDate: customer.firstInstallmentDate,
                installmentType: customer.installmentType,
              )
            : <InstallmentModel>[];

        final expectedCount = calculateInstallmentsCount(
          debt: debt,
          installmentAmount: customer.installmentAmount,
        );

        if (schedule.length != expectedCount) {
          throw Exception('Could not create the installment schedule.');
        }
      } else {
        final scheduleChanged = _hasScheduleSettingsChanged(
          customer: customer,
          debt: debt,
        );

        if (scheduleChanged) {
          schedule = _updateExistingSchedule(customer: customer, debt: debt);
        } else {
          // Keep the current schedule when only customer details changed.
          schedule = customer.schedule;
        }
      }

      final customerWithGroup = _prepareGroupData(customer);

      final preparedCustomer = PaymentStatusHelper.updateCustomer(
        customerWithGroup.copyWith(
          imageUrl: imageUrl,
          debtAmount: debt,
          installmentsCount: schedule.length,
          schedule: schedule,

          // Keep the actual recorded payments.
          paidValue: isEditing ? customer.paidValue : 0,

          // Keep the existing down payment payment record.
          isDownPaymentPaid: customer.isDownPaymentPaid,
          downPaymentPaidAmount: customer.downPaymentPaidAmount,
          downPaymentPaidAtDate: customer.downPaymentPaidAtDate,
        ),
      );

      final customerId = await TaqseetFirestoreServices.saveRecord(
        type: 'customer',
        documentId: isEditing ? customer.id : null,
        data: preparedCustomer.toMap(),
      );

      emit(AddCustomerSuccess(preparedCustomer.copyWith(id: customerId)));
    } catch (error, stackTrace) {
      print('Save customer error: $error');
      print(stackTrace);

      final message = error.toString().startsWith('Exception: ')
          ? error.toString().replaceFirst('Exception: ', '')
          : 'Could not save customer. Please check your connection and try again.';

      emit(AddCustomerFailure(message));
    }
  }
}
