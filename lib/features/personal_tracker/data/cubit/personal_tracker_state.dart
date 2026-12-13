
import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';

abstract class PersonalTrackerState {}

class PersonalTrackerInitial extends PersonalTrackerState {}

class PersonalTrackerLoading extends PersonalTrackerState {}

class PersonalTrackerLoaded extends PersonalTrackerState {
  final List<IncomeExpenseModel> records;

  PersonalTrackerLoaded(this.records);

  double get totalIncome {
    double total = 0;

    for (final record in records) {
      total += record.incomeAmount;
    }

    return total;
  }

  double get totalExpenses {
    double total = 0;

    for (final record in records) {
      total += record.expenseAmount;
    }

    return total;
  }

  double get netBalance => totalIncome - totalExpenses;
}

class PersonalTrackerError extends PersonalTrackerState {
  final String message;

  PersonalTrackerError(this.message);
}

class PersonalTrackerActionLoading extends PersonalTrackerState {
  final List<IncomeExpenseModel> records;

  PersonalTrackerActionLoading(this.records);
}
