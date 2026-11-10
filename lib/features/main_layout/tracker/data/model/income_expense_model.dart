import 'package:cloud_firestore/cloud_firestore.dart';

class IncomeExpenseModel {
  final String id;
  final String personName;
  final String? phoneNumber;
  final String? reason;
  final double incomeAmount;
  final DateTime? incomeDate;
  final double expenseAmount;
  final DateTime? expenseDate;
  final String? imageUrl;

  IncomeExpenseModel({
    required this.id,
    required this.personName,
    this.phoneNumber,
    this.reason,
    this.incomeAmount = 0,
    this.incomeDate,
    this.expenseAmount = 0,
    this.expenseDate,
    this.imageUrl,
  });

  Map<String, dynamic> toMap() {
    return {
      'personName': personName,
      'phoneNumber': phoneNumber,
      'reason': reason,
      'incomeAmount': incomeAmount,
      'incomeDate': incomeDate == null ? null : Timestamp.fromDate(incomeDate!),
      'expenseAmount': expenseAmount,
      'expenseDate': expenseDate == null
          ? null
          : Timestamp.fromDate(expenseDate!),
      'imageUrl': imageUrl,
    };
  }

  factory IncomeExpenseModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime? parseDate(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      return null;
    }

    return IncomeExpenseModel(
      id: id,
      personName: map['personName'] ?? '',
      phoneNumber: map['phoneNumber'],
      reason: map['reason'],
      incomeAmount: (map['incomeAmount'] as num?)?.toDouble() ?? 0,
      incomeDate: parseDate(map['incomeDate']),
      expenseAmount: (map['expenseAmount'] as num?)?.toDouble() ?? 0,
      expenseDate: parseDate(map['expenseDate']),
      imageUrl: map['imageUrl'],
    );
  }
}
