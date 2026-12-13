import 'package:smart_installment_management/features/cash_to_monthly_parts/data/model/cash_installment_row.dart';

class CashCalculationState {
  final List<CashInstallmentRow> rows;
  final double basePercentage;
  final int startMonth;

  const CashCalculationState({
    this.rows = const [],
    this.basePercentage = 18,
    this.startMonth = 6,
  });

  CashCalculationState copyWith({
    List<CashInstallmentRow>? rows,
    double? basePercentage,
    int? startMonth,
  }) {
    return CashCalculationState(
      rows: rows ?? this.rows,
      basePercentage: basePercentage ?? this.basePercentage,
      startMonth: startMonth ?? this.startMonth,
    );
  }
}
