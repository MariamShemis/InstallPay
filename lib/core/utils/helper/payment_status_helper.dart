import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/installment_model.dart';

class PaymentStatusHelper {
  static const String paid = 'paid';
  static const String unpaid = 'unpaid';
  static const String due = 'due';
  static const String overdue = 'overdue';
  static const String zero = 'zero';

  static const double _tolerance = 0.001;

  static DateTime? parseDate(String value) {
    final text = value.trim();

    if (text.isEmpty) return null;

    final parsed = DateTime.tryParse(text);

    if (parsed != null) {
      return DateTime(parsed.year, parsed.month, parsed.day);
    }

    final parts = text.split('/');

    if (parts.length == 3) {
      final day = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final year = int.tryParse(parts[2]);

      if (day != null && month != null && year != null) {
        final date = DateTime(year, month, day);

        if (date.year == year && date.month == month && date.day == day) {
          return date;
        }
      }
    }

    final words = text.split(' ');

    if (words.length == 3) {
      final day = int.tryParse(words[0]);
      final year = int.tryParse(words[2]);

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

      final monthText = words[1].toLowerCase();
      final monthKey = monthText.length >= 3
          ? monthText.substring(0, 3)
          : monthText;

      final month = months[monthKey];

      if (day != null && month != null && year != null) {
        final date = DateTime(year, month, day);

        if (date.year == year && date.month == month && date.day == day) {
          return date;
        }
      }
    }

    return null;
  }

  static String installmentStatus(InstallmentModel installment) {
    if (installment.amount <= _tolerance &&
        installment.paidAmount <= _tolerance) {
      return zero;
    }

    if (installment.amount > _tolerance &&
        installment.remainingAmount <= _tolerance) {
      return paid;
    }

    return statusForDate(installment.dueDate);
  }

  static String statusForDate(String dateText) {
    final date = parseDate(dateText);

    if (date == null) return unpaid;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (date.isBefore(today)) return overdue;
    if (date.isAtSameMomentAs(today)) return due;

    return unpaid;
  }


  static CustomerModel updateCustomer(CustomerModel customer) {
    final updatedSchedule = <InstallmentModel>[];

    // Update every installment status first.
    for (final installment in customer.schedule) {
      final isZeroAmount =
          installment.amount <= _tolerance &&
              installment.paidAmount <= _tolerance;

      final isFullyPaid =
          !isZeroAmount &&
              installment.remainingAmount <= _tolerance;

      updatedSchedule.add(
        installment.copyWith(
          isPaid: isFullyPaid,
          status: isZeroAmount
              ? zero
              : isFullyPaid
              ? paid
              : statusForDate(installment.dueDate),
        ),
      );
    }

    // Recalculate paid installments amount.
    double installmentsPaid = 0;

    for (final installment in updatedSchedule) {
      installmentsPaid += installment.paidAmount;
    }

    final updatedCustomer = customer.copyWith(
      schedule: updatedSchedule,
      paidValue: double.parse(installmentsPaid.toStringAsFixed(2)),
    );

    // Customer is fully paid.
    if (updatedCustomer.remainingValue <= _tolerance) {
      return updatedCustomer.copyWith(
        status: paid,
        nextDueDate: '',
        isArchived: true,
        archivedAt: updatedCustomer.archivedAt ?? DateTime.now(),
        archiveReason: updatedCustomer.isManuallyArchived
            ? 'manual'
            : 'completed',
      );
    }

    final outstandingDates = <String>[];

    // Add unpaid down payment.
    if (updatedCustomer.downPayment > _tolerance &&
        !updatedCustomer.isDownPaymentPaid) {
      outstandingDates.add(updatedCustomer.contractDate);
    }

    // Add installments that still have an unpaid balance.
    for (final installment in updatedSchedule) {
      if (installment.amount > _tolerance &&
          installment.remainingAmount > _tolerance) {
        outstandingDates.add(installment.dueDate);
      }
    }

    // Ignore invalid dates.
    outstandingDates.removeWhere(
          (date) => parseDate(date) == null,
    );

    // Sort from the earliest date to the latest.
    outstandingDates.sort((first, second) {
      return parseDate(first)!.compareTo(parseDate(second)!);
    });

    if (outstandingDates.isEmpty) {
      return updatedCustomer.copyWith(
        status: unpaid,
        nextDueDate: '',
      );
    }

    final today = DateTime.now();
    final normalizedToday = DateTime(
      today.year,
      today.month,
      today.day,
    );

    var customerStatus = unpaid;

    // Any overdue unpaid payment makes the customer overdue.
    for (final dateText in outstandingDates) {
      final date = parseDate(dateText)!;

      if (date.isBefore(normalizedToday)) {
        customerStatus = overdue;
        break;
      }

      if (date.isAtSameMomentAs(normalizedToday)) {
        customerStatus = due;
      }
    }

    return updatedCustomer.copyWith(
      status: customerStatus,
      nextDueDate: outstandingDates.first,
    );
  }
}
