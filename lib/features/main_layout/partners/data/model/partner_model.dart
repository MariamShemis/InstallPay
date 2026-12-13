enum PartnerType { admin, secondary }

class PartnerModel {
  final String id;
  final String name;
  final String? imagePath;
  final String? localImagePath;
  final String address;
  final String phone;
  final double mainCapital;
  final double profitMargin;
  final PartnerType type;
  final double partnersPercentage;
  final double partnerNetProfit;
  final double partnerNewCapital;
  final DateTime? createdAt;

  const PartnerModel({
    required this.id,
    required this.name,
    this.imagePath,
    this.localImagePath,
    required this.address,
    required this.phone,
    required this.mainCapital,
    required this.profitMargin,
    this.type = PartnerType.secondary,
    this.partnersPercentage = 0,
    this.partnerNetProfit = 0,
    this.partnerNewCapital = 0,
    this.createdAt,
  });

  bool get isAdmin => type == PartnerType.admin;

  bool get isSecondary => type == PartnerType.secondary;

  PartnerModel copyWith({
    String? id,
    String? name,
    String? imagePath,
    bool clearImagePath = false,
    String? address,
    String? phone,
    double? mainCapital,
    double? profitMargin,
    PartnerType? type,
    double? partnersPercentage,
    double? partnerNetProfit,
    double? partnerNewCapital,
    String? localImagePath,
    DateTime? createdAt,
  }) {
    return PartnerModel(
      id: id ?? this.id,
      name: name ?? this.name,
      imagePath: clearImagePath ? null : imagePath ?? this.imagePath,
      localImagePath: localImagePath ?? this.localImagePath,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      mainCapital: mainCapital ?? this.mainCapital,
      profitMargin: profitMargin ?? this.profitMargin,
      type: type ?? this.type,
      partnersPercentage: partnersPercentage ?? this.partnersPercentage,
      partnerNetProfit: partnerNetProfit ?? this.partnerNetProfit,
      partnerNewCapital: partnerNewCapital ?? this.partnerNewCapital,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'imagePath': imagePath,
      'localImagePath': localImagePath,
      'address': address,
      'phone': phone,
      'mainCapital': mainCapital,
      'profitMargin': isAdmin ? 100.0 : profitMargin,
      'partnerType': type.name,
      'partnersPercentage': partnersPercentage,
      'partnerNetProfit': partnerNetProfit,
      'partnerNewCapital': partnerNewCapital,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory PartnerModel.fromMap(Map<String, dynamic> map, {required String id}) {
    final typeValue = (map['partnerType'] ?? map['partner_type'] ?? 'secondary')
        .toString();

    final parsedType = typeValue == 'admin'
        ? PartnerType.admin
        : PartnerType.secondary;

    return PartnerModel(
      id: id,
      name: map['name']?.toString() ?? '',
      imagePath: map['imagePath']?.toString(),
      localImagePath: map['localImagePath']?.toString(),
      address: map['address']?.toString() ?? '',
      phone: map['phone']?.toString() ?? '',
      mainCapital: _toDouble(map['mainCapital']),
      profitMargin: parsedType == PartnerType.admin
          ? 100
          : _toDouble(map['profitMargin']),
      type: parsedType,
      partnersPercentage: _toDouble(map['partnersPercentage']),
      partnerNetProfit: _toDouble(map['partnerNetProfit']),
      partnerNewCapital: _toDouble(map['partnerNewCapital']),
      createdAt: _toDateTime(map['createdAt']),
    );
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime? _toDateTime(dynamic value) {
    if (value == null) return null;

    if (value is DateTime) return value;

    if (value is String) {
      return DateTime.tryParse(value);
    }

    try {
      return value.toDate() as DateTime;
    } catch (_) {
      return null;
    }
  }
}
