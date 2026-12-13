
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/features/cash_to_monthly_parts/data/cubit/cash_to_monthly_parts_state.dart';
import 'package:smart_installment_management/features/cash_to_monthly_parts/data/model/cash_installment_row.dart';

class CashToMonthlyPartsCubit extends Cubit<CashCalculationState> {
  CashToMonthlyPartsCubit() : super(const CashCalculationState());

  void calculate({
    required double cash,
    required double downPayment,
    required int months,
    required int startMonth,
    required double basePercentage,
  }) {
    if (cash <= 0 ||
        startMonth < 2 ||
        months < startMonth ||
        downPayment < 0 ||
        downPayment > cash ||
        basePercentage < 0) {
      emit(
        CashCalculationState(
          basePercentage: basePercentage,
          startMonth: startMonth,
        ),
      );
      return;
    }

    final remaining = cash - downPayment;
    final List<CashInstallmentRow> rows = [];

    for (int month = startMonth; month <= months; month++) {
      final percentage = basePercentage * (month / startMonth);

      final increaseAmount = remaining * (percentage / 100);

      final monthlyBeforeRounding =
          (remaining + increaseAmount) / month;

      final monthly = _roundUpToNextFive(monthlyBeforeRounding);

      final totalPrice = (monthly * month) + downPayment;

      rows.add(
        CashInstallmentRow(
          month: month,
          increasePercentage: percentage,
          increaseAmount: increaseAmount,
          monthly: monthly,
          totalPrice: totalPrice,
        ),
      );
    }

    emit(
      CashCalculationState(
        rows: rows,
        basePercentage: basePercentage,
        startMonth: startMonth,
      ),
    );
  }

  double _roundUpToNextFive(double value) {
    if (value <= 0) return 0;

    return ((value / 5).floor() + 1) * 5;
  }

  void clear() {
    emit(
      CashCalculationState(
        basePercentage: state.basePercentage,
        startMonth: state.startMonth,
      ),
    );
  }
}
