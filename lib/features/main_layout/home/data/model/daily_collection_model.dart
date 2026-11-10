class DailyCollectionModel {
  final String dateKey;
  final double amount;
  final int customersCount;
  final List<String> customerNames;

  const DailyCollectionModel({
    required this.dateKey,
    required this.amount,
    required this.customersCount,
    required this.customerNames,
  });

  DateTime get date {
    final parts = dateKey.split('-');

    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  String get formattedDate {
    final value = date;

    return '${value.day.toString().padLeft(2, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.year}';
  }
}