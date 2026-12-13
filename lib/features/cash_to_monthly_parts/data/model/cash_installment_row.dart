class CashInstallmentRow {
  final int month;
  final double increasePercentage;
  final double increaseAmount;
  final double monthly;
  final double totalPrice;

  const CashInstallmentRow({
    required this.month,
    required this.increasePercentage,
    required this.increaseAmount,
    required this.monthly,
    required this.totalPrice,
  });
}
