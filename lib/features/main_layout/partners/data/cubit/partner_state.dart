import 'package:smart_installment_management/features/main_layout/partners/data/model/partner_model.dart';

class PartnerState {
  final List<PartnerModel> partners;
  final double applicationCapital;
  final double homeNewCapital;
  final double totalProfit;
  final double totalPartnerNetProfit;
  final bool isLoading;
  final String? errorMessage;

  const PartnerState({
    this.partners = const [],
    this.applicationCapital = 0,
    this.homeNewCapital = 0,
    this.totalProfit = 0,
    this.totalPartnerNetProfit = 0,
    this.isLoading = false,
    this.errorMessage,
  });

  PartnerState copyWith({
    List<PartnerModel>? partners,
    double? applicationCapital,
    double? homeNewCapital,
    double? totalProfit,
    double? totalPartnerNetProfit,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PartnerState(
      partners: partners ?? this.partners,
      applicationCapital: applicationCapital ?? this.applicationCapital,
      homeNewCapital: homeNewCapital ?? this.homeNewCapital,
      totalProfit: totalProfit ?? this.totalProfit,
      totalPartnerNetProfit:
          totalPartnerNetProfit ?? this.totalPartnerNetProfit,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}
