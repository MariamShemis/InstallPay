import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/installment_model.dart';

class CustomerModel {
  final String id;
  final String customerName;
  final String customerPhone;

  final String phoneNumber1;
  final String phoneNumber2;

  final String address;
  final String groupId;
  final String groupName;
  final String imageUrl;
  final String localImagePath;

  final String contractDate;
  final String contractName;
  final double purchasePrice;
  final double sellingPrice;
  final double downPayment;
  final double debtAmount;

  final double installmentAmount;
  final String installmentType;
  final int installmentsCount;
  final String firstInstallmentDate;

  final double paidValue;
  final bool isDownPaymentPaid;
  final String downPaymentPaidAtDate;

  final String status;
  final String nextDueDate;
  final String description;
  final List<InstallmentModel> schedule;
  final double downPaymentPaidAmount;

  final bool isArchived;
  final DateTime? archivedAt;
  final String archiveReason;

  const CustomerModel({
    this.id = '',
    required this.customerName,
    required this.customerPhone,
    this.phoneNumber1 = '',
    this.phoneNumber2 = '',
    required this.address,
    this.groupId = '',
    required this.groupName,
    this.imageUrl = '',
    this.localImagePath = '',
    required this.contractDate,
    required this.contractName,
    required this.purchasePrice,
    required this.sellingPrice,
    required this.downPayment,
    required this.debtAmount,
    required this.installmentAmount,
    required this.installmentType,
    required this.installmentsCount,
    required this.firstInstallmentDate,
    required this.paidValue,
    this.isDownPaymentPaid = false,
    this.downPaymentPaidAtDate = '',
    required this.status,
    required this.nextDueDate,
    required this.description,
    this.schedule = const [],
    this.downPaymentPaidAmount = 0,
    this.isArchived = false,
    this.archivedAt,
    this.archiveReason = '',
  });

  double get totalPaid {
    final collectedDownPayment = isDownPaymentPaid
        ? (downPaymentPaidAmount > 0
        ? downPaymentPaidAmount
        : downPayment)
        : 0.0;

    return collectedDownPayment + paidValue;
  }
  // double get totalPaid {
  //   return downPaymentPaidAmount + paidValue;
  // }

  double get remainingValue {
    final remaining = sellingPrice - totalPaid;
    return remaining > 0 ? remaining : 0.0;
  }

  double get paymentProgress {
    if (sellingPrice <= 0) return 0.0;

    return (totalPaid / sellingPrice).clamp(0.0, 1.0);
  }

  bool get isCompleted => remainingValue <= 0.001;

  bool get isManuallyArchived => archiveReason == 'manual';

  Map<String, dynamic> toMap() {
    final primaryPhone = phoneNumber1.trim().isNotEmpty
        ? phoneNumber1.trim()
        : customerPhone.trim();

    return {
      'customerName': customerName,
      'customerPhone': primaryPhone,
      'phoneNumber1': primaryPhone,
      'phoneNumber2': phoneNumber2,
      'address': address,
      'groupId': groupId,
      'groupName': groupName,
      'imageUrl': imageUrl,
      'localImagePath': localImagePath,
      'contractDate': contractDate,
      'contractName': contractName,
      'purchasePrice': purchasePrice,
      'sellingPrice': sellingPrice,
      'downPayment': downPayment,
      'debtAmount': debtAmount,
      'installmentAmount': installmentAmount,
      'installmentType': installmentType,
      'installmentsCount': installmentsCount,
      'firstInstallmentDate': firstInstallmentDate,
      'paidValue': paidValue,
      'isDownPaymentPaid': isDownPaymentPaid,
      'downPaymentPaidAtDate': downPaymentPaidAtDate,
      'status': status,
      'nextDueDate': nextDueDate,
      'description': description,
      'schedule': schedule.map((item) => item.toMap()).toList(),
      'downPaymentPaidAmount': downPaymentPaidAmount,
      'isArchived': isArchived,
      'archivedAt': archivedAt,
      'archiveReason': archiveReason,
    };
  }

  factory CustomerModel.fromMap(
    Map<String, dynamic> map, {
    String documentId = '',
  }) {
    final rawSchedule = map['schedule'];
    final List<InstallmentModel> parsedSchedule = [];

    if (rawSchedule is List) {
      for (final item in rawSchedule) {
        if (item is Map) {
          parsedSchedule.add(
            InstallmentModel.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    DateTime? parsedArchivedAt;
    final rawArchivedAt = map['archivedAt'];

    if (rawArchivedAt is Timestamp) {
      parsedArchivedAt = rawArchivedAt.toDate();
    } else if (rawArchivedAt is DateTime) {
      parsedArchivedAt = rawArchivedAt;
    } else if (rawArchivedAt is String) {
      parsedArchivedAt = DateTime.tryParse(rawArchivedAt);
    }

    // Migrate old customerPhone data into phoneNumber1.
    final oldPhone = map['customerPhone']?.toString() ?? '';
    final savedPhone1 = map['phoneNumber1']?.toString() ?? '';

    final primaryPhone = savedPhone1.trim().isNotEmpty ? savedPhone1 : oldPhone;

    return CustomerModel(
      id: documentId.isNotEmpty ? documentId : map['id']?.toString() ?? '',
      customerName: map['customerName']?.toString() ?? '',
      customerPhone: primaryPhone,
      phoneNumber1: primaryPhone,
      phoneNumber2: map['phoneNumber2']?.toString() ?? '',
      address: map['address']?.toString() ?? '',
      groupId: map['groupId']?.toString() ?? '',
      groupName: map['groupName']?.toString() ?? 'Other',
      imageUrl: map['imageUrl']?.toString() ?? '',
      localImagePath: map['localImagePath']?.toString() ?? '',
      contractDate: map['contractDate']?.toString() ?? '',
      contractName: map['contractName']?.toString() ?? '',
      purchasePrice: (map['purchasePrice'] as num?)?.toDouble() ?? 0,
      sellingPrice: (map['sellingPrice'] as num?)?.toDouble() ?? 0,
      downPayment: (map['downPayment'] as num?)?.toDouble() ?? 0,
      debtAmount: (map['debtAmount'] as num?)?.toDouble() ?? 0,
      installmentAmount: (map['installmentAmount'] as num?)?.toDouble() ?? 0,
      installmentType: map['installmentType']?.toString() ?? 'Monthly',
      installmentsCount: (map['installmentsCount'] as num?)?.toInt() ?? 0,
      firstInstallmentDate: map['firstInstallmentDate']?.toString() ?? '',
      paidValue: (map['paidValue'] as num?)?.toDouble() ?? 0,
      isDownPaymentPaid: map['isDownPaymentPaid'] == true,
      downPaymentPaidAtDate: map['downPaymentPaidAtDate']?.toString() ?? '',
      status: map['status']?.toString() ?? 'Up to Date',
      nextDueDate: map['nextDueDate']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      schedule: parsedSchedule,
      downPaymentPaidAmount:
          (map['downPaymentPaidAmount'] as num?)?.toDouble() ??
          ((map['isDownPaymentPaid'] == true)
              ? ((map['downPayment'] as num?)?.toDouble() ?? 0)
              : 0),
      isArchived: map['isArchived'] == true,
      archivedAt: parsedArchivedAt,
      archiveReason: map['archiveReason']?.toString() ?? '',
    );
  }

  CustomerModel copyWith({
    String? id,
    String? customerName,
    String? customerPhone,
    String? phoneNumber1,
    String? phoneNumber2,
    String? address,
    String? groupId,
    String? groupName,
    String? imageUrl,
    String? contractDate,
    String? contractName,
    double? purchasePrice,
    double? sellingPrice,
    double? downPayment,
    double? debtAmount,
    double? installmentAmount,
    String? installmentType,
    int? installmentsCount,
    String? firstInstallmentDate,
    double? paidValue,
    bool? isDownPaymentPaid,
    String? downPaymentPaidAtDate,
    String? status,
    String? nextDueDate,
    String? description,
    List<InstallmentModel>? schedule,
    double? downPaymentPaidAmount,
    bool? isArchived,
    DateTime? archivedAt,
    String? archiveReason,
    String? localImagePath,
    bool clearArchivedAt = false,
  }) {
    final updatedPhone1 = phoneNumber1 ?? customerPhone ?? this.phoneNumber1;

    return CustomerModel(
      id: id ?? this.id,
      customerName: customerName ?? this.customerName,
      customerPhone: updatedPhone1.isNotEmpty
          ? updatedPhone1
          : customerPhone ?? this.customerPhone,
      phoneNumber1: updatedPhone1,
      phoneNumber2: phoneNumber2 ?? this.phoneNumber2,
      address: address ?? this.address,
      groupId: groupId ?? this.groupId,
      groupName: groupName ?? this.groupName,
      imageUrl: imageUrl ?? this.imageUrl,
      localImagePath: localImagePath ?? this.localImagePath,
      contractDate: contractDate ?? this.contractDate,
      contractName: contractName ?? this.contractName,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      downPayment: downPayment ?? this.downPayment,
      debtAmount: debtAmount ?? this.debtAmount,
      installmentAmount: installmentAmount ?? this.installmentAmount,
      installmentType: installmentType ?? this.installmentType,
      installmentsCount: installmentsCount ?? this.installmentsCount,
      firstInstallmentDate: firstInstallmentDate ?? this.firstInstallmentDate,
      paidValue: paidValue ?? this.paidValue,
      isDownPaymentPaid: isDownPaymentPaid ?? this.isDownPaymentPaid,
      downPaymentPaidAtDate:
          downPaymentPaidAtDate ?? this.downPaymentPaidAtDate,
      status: status ?? this.status,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      description: description ?? this.description,
      schedule: schedule ?? this.schedule,
      downPaymentPaidAmount:
          downPaymentPaidAmount ?? this.downPaymentPaidAmount,
      isArchived: isArchived ?? this.isArchived,
      archivedAt: clearArchivedAt ? null : archivedAt ?? this.archivedAt,
      archiveReason: archiveReason ?? this.archiveReason,
    );
  }
}
