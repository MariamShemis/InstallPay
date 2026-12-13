import 'package:intl/intl.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';

enum BulkPaymentPeriod { currentWeek, currentMonth }

class BulkInstallmentCandidate {
  final CustomerModel customer;
  final int installmentIndex;
  final DateTime dueDate;
  final double remainingAmount;
  final bool isDownPayment;

  const BulkInstallmentCandidate({
    required this.customer,
    required this.installmentIndex,
    required this.dueDate,
    required this.remainingAmount,
    this.isDownPayment = false,
  });
}

class BulkInstallmentPaymentService {
  static const double _epsilon = 0.001;

  static DateTime? _parseDate(String? value) {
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

  static DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static DateTime _getWeekStart(DateTime date) {
    final day = _dateOnly(date);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  static DateTime _getWeekEnd(DateTime date) {
    return _getWeekStart(date).add(const Duration(days: 6));
  }

  static DateTime _getMonthStart(DateTime date) {
    return DateTime(date.year, date.month, 1);
  }

  static DateTime _getMonthEnd(DateTime date) {
    return DateTime(date.year, date.month + 1, 0);
  }

  static List<BulkInstallmentCandidate> getCandidates({
    required List<CustomerModel> customers,
    required BulkPaymentPeriod period,
    DateTime? referenceDate,
  }) {
    final today = _dateOnly(referenceDate ?? DateTime.now());

    late final DateTime startDate;
    late final DateTime endDate;

    switch (period) {
      case BulkPaymentPeriod.currentWeek:
        startDate = _getWeekStart(today);
        endDate = _getWeekEnd(today);
        break;

      case BulkPaymentPeriod.currentMonth:
        startDate = _getMonthStart(today);
        endDate = _getMonthEnd(today);
        break;
    }

    final candidates = <BulkInstallmentCandidate>[];

    for (final customer in customers) {
      // المقدم يُفحص بشكل مستقل عن جدول الأقساط.
      if (customer.downPayment > _epsilon && !customer.isDownPaymentPaid) {
        final contractDate = _parseDate(customer.contractDate);

        if (contractDate != null) {
          final dueDate = _dateOnly(contractDate);

          final isWithinPeriod =
              !dueDate.isBefore(startDate) && !dueDate.isAfter(endDate);

          if (isWithinPeriod) {
            candidates.add(
              BulkInstallmentCandidate(
                customer: customer,
                installmentIndex: -1,
                dueDate: dueDate,
                remainingAmount: customer.downPayment,
                isDownPayment: true,
              ),
            );
          }
        }
      }

      if (customer.isCompleted || customer.schedule.isEmpty) {
        continue;
      }

      for (
        int installmentIndex = 0;
        installmentIndex < customer.schedule.length;
        installmentIndex++
      ) {
        final installment = customer.schedule[installmentIndex];

        if (installment.isPaid) continue;

        final remainingAmount = installment.remainingAmount;

        if (remainingAmount <= _epsilon) continue;

        final parsedDueDate = _parseDate(installment.dueDate);

        if (parsedDueDate == null) continue;

        final dueDate = _dateOnly(parsedDueDate);

        final isWithinPeriod =
            !dueDate.isBefore(startDate) && !dueDate.isAfter(endDate);

        if (!isWithinPeriod) continue;

        candidates.add(
          BulkInstallmentCandidate(
            customer: customer,
            installmentIndex: installmentIndex,
            dueDate: dueDate,
            remainingAmount: remainingAmount,
          ),
        );
      }
    }

    candidates.sort((first, second) {
      final dateComparison = first.dueDate.compareTo(second.dueDate);

      if (dateComparison != 0) return dateComparison;

      if (first.isDownPayment != second.isDownPayment) {
        return first.isDownPayment ? -1 : 1;
      }

      final nameComparison = first.customer.customerName.compareTo(
        second.customer.customerName,
      );

      if (nameComparison != 0) return nameComparison;

      return first.installmentIndex.compareTo(second.installmentIndex);
    });

    return candidates;
  }
}
