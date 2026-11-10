import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/services/cloudinary_services.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/cubit/partner_state.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/model/partner_model.dart';

class PartnerCubit extends Cubit<PartnerState> {
  PartnerCubit() : super(const PartnerState());

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  static PartnerCubit get(context) => BlocProvider.of<PartnerCubit>(context);

  double _homeNewCapital = 0;
  bool _hasHomeCapital = false;

  bool _isSavingCalculatedValues = false;

  double get secondaryProfitTotal {
    double total = 0;

    for (final partner in state.partners) {
      if (partner.isSecondary) {
        total += partner.profitMargin;
      }
    }

    return total;
  }

  // Admin always has a 100% profit factor.
  double get adminProfitMargin => 100;

  Future<void> loadPartners() async {
    emit(state.copyWith(isLoading: true, clearError: true));

    try {
      await _subscription?.cancel();

      _subscription = TaqseetFirestoreServices.recordsStream(type: 'partner')
          .listen(
            (snapshot) {
              if (isClosed) return;

              final partners = <PartnerModel>[];

              for (final document in snapshot.docs) {
                partners.add(
                  PartnerModel.fromMap(document.data(), id: document.id),
                );
              }

              _updateCalculatedState(partners);

              // Synchronize missing or outdated calculated values.
              _syncCalculatedValues();
            },
            onError: (error) {
              if (isClosed) return;

              emit(
                state.copyWith(
                  isLoading: false,
                  errorMessage: error.toString(),
                ),
              );
            },
          );
    } catch (error) {
      if (isClosed) return;

      emit(state.copyWith(isLoading: false, errorMessage: error.toString()));
    }
  }

  Future<void> updateHomeNewCapital(double value) async {
    if (!value.isFinite || value < 0) return;
    final isFirstUpdate = !_hasHomeCapital;
    _hasHomeCapital = true;

    if (!isFirstUpdate && (_homeNewCapital - value).abs() < 0.01) {
      return;
    }
    _homeNewCapital = value;
    _updateCalculatedState(state.partners);
    await _syncCalculatedValues();
  }

  void _updateCalculatedState(List<PartnerModel> partners) {
    double totalCapital = 0;
    for (final partner in partners) {
      totalCapital += partner.mainCapital;
    }

    final totalProfit = _homeNewCapital - totalCapital;
    final calculatedPartners = <PartnerModel>[];
    double secondaryNetProfit = 0;

    for (final partner in partners) {
      if (!partner.isSecondary) continue;
      final capitalPercentage = totalCapital > 0
          ? (partner.mainCapital / totalCapital) * 100
          : 0.0;
      final netProfit = totalProfit > 0
          ? (capitalPercentage / 100) *
                (partner.profitMargin / 100) *
                totalProfit
          : 0.0;
      secondaryNetProfit += netProfit;
      calculatedPartners.add(
        partner.copyWith(
          partnersPercentage: capitalPercentage,
          partnerNetProfit: netProfit,
          partnerNewCapital: partner.mainCapital + netProfit,
        ),
      );
    }

    for (final partner in partners) {
      if (!partner.isAdmin) continue;
      final capitalPercentage = totalCapital > 0
          ? (partner.mainCapital / totalCapital) * 100
          : 0.0;
      final adminNetProfit = totalProfit - secondaryNetProfit;
      calculatedPartners.add(
        partner.copyWith(
          profitMargin: 100,
          partnersPercentage: capitalPercentage,
          partnerNetProfit: adminNetProfit,
          partnerNewCapital: partner.mainCapital + adminNetProfit,
        ),
      );
    }

    final totalNetProfit = calculatedPartners.fold<double>(
      0,
      (total, partner) => total + partner.partnerNetProfit,
    );
    emit(
      state.copyWith(
        partners: calculatedPartners,
        applicationCapital: totalCapital,
        homeNewCapital: _homeNewCapital,
        totalProfit: totalProfit,
        totalPartnerNetProfit: totalNetProfit,
        isLoading: false,
        clearError: true,
      ),
    );
  }

  Future<bool> addPartner(PartnerModel partner, {File? imageFile}) async {
    try {
      final currentPartners = List<PartnerModel>.from(state.partners);

      if (partner.isAdmin && currentPartners.any((item) => item.isAdmin)) {
        throw Exception('onlyOneAdminAllowed');
      }
      _validateProfit(partner.profitMargin);
      String? imageUrl = partner.imagePath;
      if (imageFile != null) {
        imageUrl = await CloudinaryServices.uploadImage(imageFile);
      }

      final partnerToSave = partner.copyWith(
        imagePath: imageUrl,
        profitMargin: partner.isAdmin ? 100 : partner.profitMargin,
      );
      final savedId = await TaqseetFirestoreServices.saveRecord(
        type: 'partner',
        data: partnerToSave.toMap(),
        documentId: partner.id.isEmpty ? null : partner.id,
      );

      final updatedPartners = List<PartnerModel>.from(currentPartners)
        ..add(partnerToSave.copyWith(id: savedId));
      _updateCalculatedState(updatedPartners);
      await _syncCalculatedValues();
      return true;
    } catch (error) {
      _emitError(error);
      return false;
    }
  }

  Future<bool> updatePartner(PartnerModel partner, {File? imageFile}) async {
    try {
      final currentPartners = List<PartnerModel>.from(state.partners);
      final index = currentPartners.indexWhere((item) => item.id == partner.id);
      if (index == -1) {
        throw Exception('partnerNotFound');
      }
      if (partner.isAdmin &&
          currentPartners.any(
            (item) => item.isAdmin && item.id != partner.id,
          )) {
        throw Exception('onlyOneAdminAllowed');
      }
      _validateProfit(partner.profitMargin);
      String? imageUrl = partner.imagePath;
      if (imageFile != null) {
        imageUrl = await CloudinaryServices.uploadImage(imageFile);
      }

      final updatedPartner = partner.copyWith(
        imagePath: imageUrl,
        profitMargin: partner.isAdmin ? 100 : partner.profitMargin,
      );
      currentPartners[index] = updatedPartner;
      await TaqseetFirestoreServices.saveRecord(
        type: 'partner',
        documentId: updatedPartner.id,
        data: updatedPartner.toMap(),
      );
      _updateCalculatedState(currentPartners);
      await _syncCalculatedValues();
      return true;
    } catch (error) {
      _emitError(error);
      return false;
    }
  }

  Future<bool> deletePartner(String partnerId) async {
    try {
      final currentPartners = List<PartnerModel>.from(state.partners);
      final index = currentPartners.indexWhere((item) => item.id == partnerId);
      if (index == -1) {
        throw Exception('partnerNotFound');
      }
      await TaqseetFirestoreServices.deleteRecord(documentId: partnerId);
      currentPartners.removeAt(index);
      _updateCalculatedState(currentPartners);
      await _syncCalculatedValues();
      return true;
    } catch (error) {
      _emitError(error);
      return false;
    }
  }

  void _validateProfit(double profit) {
    if (!profit.isFinite || profit < 0 || profit > 100) {
      throw Exception('invalidProfitMargin');
    }
  }

  Future<void> _syncCalculatedValues() async {
    if (_isSavingCalculatedValues || isClosed || !_hasHomeCapital) {
      return;
    }

    _isSavingCalculatedValues = true;
    try {
      final partners = state.partners;
      for (final partner in partners) {
        final document = await TaqseetFirestoreServices.getRecord(
          documentId: partner.id,
        );
        if (!document.exists) continue;
        final data = document.data() ?? {};
        final needsUpdate =
            _readAmount(data['partnersPercentage']) !=
                partner.partnersPercentage ||
            _readAmount(data['partnerNetProfit']) != partner.partnerNetProfit ||
            _readAmount(data['partnerNewCapital']) !=
                partner.partnerNewCapital ||
            (partner.isAdmin && _readAmount(data['profitMargin']) != 100);

        if (!needsUpdate) continue;
        await TaqseetFirestoreServices.saveRecord(
          type: 'partner',
          documentId: partner.id,
          data: {
            'profitMargin': partner.isAdmin ? 100.0 : partner.profitMargin,
            'partnersPercentage': partner.partnersPercentage,
            'partnerNetProfit': partner.partnerNetProfit,
            'partnerNewCapital': partner.partnerNewCapital,
          },
        );
      }

      final summaryData = {
        'applicationCapital': state.applicationCapital,
        'homeNewCapital': state.homeNewCapital,
        'totalProfit': state.totalProfit,
        'totalPartnerNetProfit': state.totalPartnerNetProfit,
        'secondaryProfitTotal': secondaryProfitTotal,
        'adminProfitMargin': 100.0,
      };

      final summaryDocument = await TaqseetFirestoreServices.getRecord(
        documentId: 'application_capital_summary',
      );

      final oldSummary = summaryDocument.data() ?? {};

      bool summaryNeedsUpdate = !summaryDocument.exists;

      for (final entry in summaryData.entries) {
        final oldValue = _readAmount(oldSummary[entry.key]);
        final newValue = (entry.value as num).toDouble();

        if ((oldValue - newValue).abs() > 0.01 ||
            !oldSummary.containsKey(entry.key)) {
          summaryNeedsUpdate = true;
          break;
        }
      }

      if (summaryNeedsUpdate) {
        await TaqseetFirestoreServices.savePartnerSummary(
          data: summaryData,
        );
      }
    } catch (error) {
      _emitError(error);
    } finally {
      _isSavingCalculatedValues = false;
    }
  }

  double _readAmount(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  void _emitError(Object error) {
    if (isClosed) return;

    emit(
      state.copyWith(
        errorMessage: error.toString().replaceFirst('Exception: ', ''),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
