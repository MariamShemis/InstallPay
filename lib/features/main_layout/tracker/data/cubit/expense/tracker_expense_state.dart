import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';

abstract class TrackerExpenseState {}

class TrackerExpenseInitial extends TrackerExpenseState {}

class TrackerExpenseLoading extends TrackerExpenseState {}

class TrackerExpenseLoaded extends TrackerExpenseState {
  final List<IncomeExpenseModel> records;

  TrackerExpenseLoaded(this.records);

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

class TrackerExpenseError extends TrackerExpenseState {
  final String message;

  TrackerExpenseError(this.message);
}

class TrackerExpenseActionLoading extends TrackerExpenseState {
  final List<IncomeExpenseModel> records;

  TrackerExpenseActionLoading(this.records);
}