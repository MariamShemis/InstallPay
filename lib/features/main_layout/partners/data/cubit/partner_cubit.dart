import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/cubit/partner_state.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/model/partner_model.dart';

class PartnerCubit extends Cubit<PartnerState> {
  PartnerCubit() : super(const PartnerState());

  StreamSubscription<List<Map<String, dynamic>>>? _subscription;

  static PartnerCubit get(context) => BlocProvider.of<PartnerCubit>(context);

  double _homeNewCapital = 0;
  bool _hasHomeCapital = false;

  bool _isSavingCalculatedValues = false;
  bool _hasPendingCalculatedSync = false;

  double _profitBaseline = 0;
  bool _hasProfitBaseline = false;
  bool _skipNextProjectStreamEvent = false;
  bool _isProjectOperationInProgress = false;
  Completer<void>? _calculatedSyncCompleter;

  double get secondaryProfitTotal {
    double total = 0;

    for (final partner in state.partners) {
      if (partner.isSecondary) {
        total += partner.profitMargin;
      }
    }

    return total;
  }

  double get availableSecondaryProfit {
    final remaining = 100 - secondaryProfitTotal;
    return remaining < 0 ? 0 : remaining;
  }

  double get adminProfitMargin {
    return availableSecondaryProfit;
  }

  void _validateSecondaryProfitTotal(
    List<PartnerModel> partners, {
    String? excludedPartnerId,
  }) {
    for (final partner in partners) {
      if (partner.isSecondary) {
        _validateProfit(partner.profitMargin);
      }
    }
  }

  double _getSecondaryProfitTotal(List<PartnerModel> partners) {
    double total = 0;

    for (final partner in partners) {
      if (partner.isSecondary) {
        total += partner.profitMargin;
      }
    }

    return total;
  }

  Future<void> loadPartners() async {
    if (isClosed) return;

    emit(state.copyWith(isLoading: true, clearError: true));

    try {
      await _subscription?.cancel();

      // قراءة الشركاء من قاعدة البيانات المحلية أولًا.
      final localRecords = await TaqseetFirestoreServices.getLocalRecords(
        type: 'partner',
      );

      if (isClosed) return;

      final localPartners = <PartnerModel>[];

      for (final record in localRecords) {
        final id = record['id']?.toString() ?? '';

        if (id.isEmpty) continue;

        localPartners.add(PartnerModel.fromMap(record, id: id));
      }

      // تحميل بيانات رأس المال بدون تصفير القيمة القادمة من HomeCubit.
      await _loadInitialFinancialState();

      if (isClosed) return;

      // عرض الشركاء فورًا.
      if (_hasHomeCapital) {
        _updateCalculatedState(localPartners);
        unawaited(_syncCalculatedValues());
      } else {
        _emitPartnersWithoutCalculation(localPartners);
      }

      if (isClosed) return;

      // متابعة التغييرات المحلية.
      _subscription =
          TaqseetFirestoreServices.localRecordsStream(type: 'partner').listen(
            (records) {
              if (isClosed) return;

              if (_isProjectOperationInProgress) {
                _skipNextProjectStreamEvent = false;
                return;
              }

              if (_skipNextProjectStreamEvent) {
                _skipNextProjectStreamEvent = false;
                return;
              }

              final partners = <PartnerModel>[];

              for (final record in records) {
                final id = record['id']?.toString() ?? '';

                if (id.isEmpty) continue;

                partners.add(PartnerModel.fromMap(record, id: id));
              }

              if (_hasHomeCapital) {
                _updateCalculatedState(partners);
                unawaited(_syncCalculatedValues());
              } else {
                _emitPartnersWithoutCalculation(partners);
              }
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

      // مزامنة السحابة في الخلفية.
      unawaited(_syncCloudAndRefreshFinancialData());
    } catch (error, stackTrace) {
      debugPrint('Load partners error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!isClosed) {
        emit(state.copyWith(isLoading: false, errorMessage: error.toString()));
      }
    }
  }

  void _emitPartnersWithoutCalculation(List<PartnerModel> partners) {
    if (isClosed) return;

    double totalCapital = 0;

    final displayPartners = <PartnerModel>[];

    for (final partner in partners) {
      totalCapital += partner.mainCapital;

      displayPartners.add(
        partner.copyWith(
          partnersPercentage: 0,
          partnerNetProfit: 0,
          partnerNewCapital: partner.mainCapital,
          profitMargin: partner.isAdmin ? 100 : partner.profitMargin,
        ),
      );
    }

    emit(
      state.copyWith(
        partners: displayPartners,
        applicationCapital: totalCapital,
        homeNewCapital: _hasHomeCapital ? _homeNewCapital : 0,
        totalProfit: 0,
        totalPartnerNetProfit: 0,
        isLoading: false,
        clearError: true,
      ),
    );
  }

  Future<void> _syncCloudAndRefreshFinancialData() async {
    try {
      await _syncInitialData();

      if (isClosed) return;

      await _loadInitialFinancialState();

      if (isClosed) return;

      final records = await TaqseetFirestoreServices.getLocalRecords(
        type: 'partner',
      );

      if (isClosed) return;

      final partners = <PartnerModel>[];

      for (final record in records) {
        final id = record['id']?.toString() ?? '';

        if (id.isEmpty) continue;

        partners.add(PartnerModel.fromMap(record, id: id));
      }

      if (_hasHomeCapital) {
        _updateCalculatedState(partners);
        unawaited(_syncCalculatedValues());
      } else {
        _emitPartnersWithoutCalculation(partners);
      }
    } catch (error, stackTrace) {
      debugPrint('Background partners sync error: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _syncInitialData() async {
    try {
      await TaqseetFirestoreServices.syncFromCloud(type: 'partner');
    } catch (error) {
      debugPrint('Partners sync failed: $error');
    }
    try {
      await TaqseetFirestoreServices.syncFromCloud(type: 'partner_summary');
    } catch (error) {
      debugPrint('Partner summary sync failed: $error');
    }
    try {
      await TaqseetFirestoreServices.syncFromCloud(type: 'project_archive');
    } catch (error) {
      debugPrint('Project archives sync failed: $error');
    }
  }

  Future<void> _waitForCalculatedSync() async {
    final activeSync = _calculatedSyncCompleter;

    if (activeSync != null) {
      await activeSync.future;
    }
  }

  Future<void> _loadInitialFinancialState() async {
    final projectState = await TaqseetFirestoreServices.getLocalProjectState();

    final summaryRecords = await TaqseetFirestoreServices.getLocalRecords(
      type: 'partner_summary',
    );

    final partnerRecords = await TaqseetFirestoreServices.getLocalRecords(
      type: 'partner',
    );

    Map<String, dynamic>? summary;

    for (final record in summaryRecords) {
      if (record['id']?.toString() == 'application_capital_summary') {
        summary = record;
        break;
      }
    }

    double totalCapital = 0;

    for (final record in partnerRecords) {
      totalCapital += _readAmount(record['mainCapital']);
    }

    if (projectState != null) {
      _profitBaseline = _readAmount(projectState['profit_baseline']);

      _hasProfitBaseline = true;
    } else if (summary != null && summary.containsKey('profitBaseline')) {
      _profitBaseline = _readAmount(summary['profitBaseline']);

      _hasProfitBaseline = true;
    } else if (!_hasProfitBaseline) {
      _profitBaseline = totalCapital;
      _hasProfitBaseline = true;
    }

    // لا تستبدلي قيمة HomeCubit بقيمة قديمة من الملخص.
    if (!_hasHomeCapital) {
      if (summary != null && summary.containsKey('homeNewCapital')) {
        _homeNewCapital = _readAmount(summary['homeNewCapital']);

        _hasHomeCapital = true;
      } else if (summary != null && summary.containsKey('applicationCapital')) {
        _homeNewCapital = _readAmount(summary['applicationCapital']);

        _hasHomeCapital = true;
      }
    }

    debugPrint('========== PROJECT FINANCIAL STATE ==========');
    debugPrint('Total capital: $totalCapital');
    debugPrint('Profit baseline: $_profitBaseline');
    debugPrint('Home new capital: $_homeNewCapital');
    debugPrint('Has home capital: $_hasHomeCapital');
    debugPrint('Summary found: ${summary != null}');
    debugPrint('Project state found: ${projectState != null}');
    debugPrint('=============================================');
  }

  Future<void> updateHomeNewCapital(double value) async {
    if (isClosed ||
        _isProjectOperationInProgress ||
        !value.isFinite ||
        value < 0) {
      return;
    }

    if (_hasHomeCapital && (_homeNewCapital - value).abs() < 0.01) {
      return;
    }

    _homeNewCapital = value;
    _hasHomeCapital = true;

    // لا نحسب أو نحفظ ملخصًا قبل تحميل الشركاء.
    if (state.partners.isEmpty) {
      return;
    }

    _updateCalculatedState(state.partners);

    await _syncCalculatedValues();
  }

  // void _updateCalculatedState(List<PartnerModel> partners) {
  //   double totalCapital = 0;
  //
  //   for (final partner in partners) {
  //     totalCapital += partner.mainCapital;
  //   }
  //
  //   if (!_hasProfitBaseline) {
  //     _profitBaseline = totalCapital;
  //     _hasProfitBaseline = true;
  //   }
  //
  //   final totalProfit = _homeNewCapital - totalCapital;
  //
  //   final calculatedPartners = <PartnerModel>[];
  //   final secondaryPartners = <PartnerModel>[];
  //   final adminPartners = <PartnerModel>[];
  //
  //   for (final partner in partners) {
  //     if (partner.isAdmin) {
  //       adminPartners.add(partner);
  //     } else {
  //       secondaryPartners.add(partner);
  //     }
  //   }
  //
  //   double secondaryNetProfit = 0;
  //
  //   // حساب أرباح الشركاء الثانويين حسب حصة رأس المال
  //   // ونسبة استحقاق كل شريك للربح.
  //   for (final partner in secondaryPartners) {
  //     final capitalPercentage = totalCapital > 0
  //         ? partner.mainCapital / totalCapital
  //         : 0.0;
  //
  //     final netProfit =
  //         totalProfit * capitalPercentage * (partner.profitMargin / 100);
  //
  //     secondaryNetProfit += netProfit;
  //
  //     calculatedPartners.add(
  //       partner.copyWith(
  //         partnersPercentage: capitalPercentage * 100,
  //         partnerNetProfit: netProfit,
  //         partnerNewCapital: partner.mainCapital + netProfit,
  //       ),
  //     );
  //   }
  //
  //   // الأدمن يحصل على باقي الربح بعد خصم أرباح الشركاء الثانويين.
  //   final adminNetProfit = totalProfit - secondaryNetProfit;
  //
  //   if (adminPartners.isNotEmpty) {
  //     for (int i = 0; i < adminPartners.length; i++) {
  //       final partner = adminPartners[i];
  //
  //       final capitalPercentage = totalCapital > 0
  //           ? partner.mainCapital / totalCapital
  //           : 0.0;
  //
  //       final profit = i == 0 ? adminNetProfit : 0.0;
  //
  //       calculatedPartners.add(
  //         partner.copyWith(
  //           profitMargin: 100,
  //           partnersPercentage: capitalPercentage * 100,
  //           partnerNetProfit: profit,
  //           partnerNewCapital: partner.mainCapital + profit,
  //         ),
  //       );
  //     }
  //   } else if (calculatedPartners.isNotEmpty) {
  //     // في حالة عدم وجود أدمن، يضاف باقي الربح لآخر شريك.
  //     final lastPartner = calculatedPartners.removeLast();
  //
  //     calculatedPartners.add(
  //       lastPartner.copyWith(
  //         partnerNetProfit: lastPartner.partnerNetProfit + adminNetProfit,
  //         partnerNewCapital: lastPartner.partnerNewCapital + adminNetProfit,
  //       ),
  //     );
  //   }
  //
  //   _profitBaseline = totalCapital;
  //   _hasProfitBaseline = true;
  //
  //   double totalNetProfit = 0;
  //   double totalNewPartnerCapital = 0;
  //
  //   for (final partner in calculatedPartners) {
  //     totalNetProfit += partner.partnerNetProfit;
  //     totalNewPartnerCapital += partner.partnerNewCapital;
  //   }
  //
  //   debugPrint('========== PARTNER PROFIT CALCULATION ==========');
  //   debugPrint('Main Capital: $totalCapital');
  //   debugPrint('New Capital: $_homeNewCapital');
  //   debugPrint('Total Profit: $totalProfit');
  //   debugPrint('Secondary Profit: $secondaryNetProfit');
  //   debugPrint('Admin Profit: $adminNetProfit');
  //   debugPrint('Total Distributed Profit: $totalNetProfit');
  //   debugPrint('Total New Partner Capital: $totalNewPartnerCapital');
  //   debugPrint('Difference: ${_homeNewCapital - totalNewPartnerCapital}');
  //   debugPrint('================================================');
  //
  //   if (isClosed) return;
  //
  //   emit(
  //     state.copyWith(
  //       partners: calculatedPartners,
  //       applicationCapital: totalCapital,
  //       homeNewCapital: _homeNewCapital,
  //       totalProfit: totalProfit,
  //       totalPartnerNetProfit: totalNetProfit,
  //       isLoading: false,
  //       clearError: true,
  //     ),
  //   );
  // }

  Future<bool> addPartner(PartnerModel partner, {File? imageFile}) async {
    try {
      debugPrint('========== ADD PARTNER START ==========');
      debugPrint('Name: ${partner.name}');
      debugPrint('Type: ${partner.type}');
      debugPrint('Capital: ${partner.mainCapital}');
      debugPrint('Profit: ${partner.profitMargin}');
      debugPrint('Current partners: ${state.partners.length}');
      debugPrint('Home new capital: $_homeNewCapital');
      debugPrint('Has home capital: $_hasHomeCapital');

      final currentPartners = List<PartnerModel>.from(state.partners);

      if (partner.isAdmin && currentPartners.any((item) => item.isAdmin)) {
        throw Exception('onlyOneAdminAllowed');
      }

      _validateProfit(partner.profitMargin);

      final partnerToSave = partner.copyWith(
        profitMargin: partner.isAdmin ? 100 : partner.profitMargin,
      );

      final partnersToValidate = List<PartnerModel>.from(currentPartners)
        ..add(partnerToSave);

      _validateSecondaryProfitTotal(partnersToValidate);

      String? imagePath = partner.imagePath;

      if (imageFile != null) {
        debugPrint('Saving partner image...');
        imagePath = await LocalImageService.saveImageLocally(imageFile);
      }

      final finalPartner = partnerToSave.copyWith(
        imagePath: imagePath,
        createdAt: partner.createdAt ?? DateTime.now(),
      );
      debugPrint('Saving partner record to database...');
      final savedId = await TaqseetFirestoreServices.saveRecord(
        type: 'partner',
        data: finalPartner.toMap(),
        documentId: finalPartner.id.isEmpty ? null : finalPartner.id,
      );

      debugPrint('Partner saved. ID: $savedId');

      final updatedPartners = List<PartnerModel>.from(currentPartners)
        ..add(finalPartner.copyWith(id: savedId));

      _updateCalculatedState(updatedPartners);

      debugPrint('Partner state updated.');

      await _syncCalculatedValues();

      debugPrint('Partner calculated values sync requested.');
      debugPrint('========== ADD PARTNER SUCCESS ==========');

      return true;
    } catch (error, stackTrace) {
      debugPrint('========== ADD PARTNER FAILED ==========');
      debugPrint('Error: $error');
      debugPrintStack(stackTrace: stackTrace);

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

      final oldPartner = currentPartners[index];

      if (partner.isAdmin &&
          currentPartners.any(
            (item) => item.isAdmin && item.id != partner.id,
          )) {
        throw Exception('onlyOneAdminAllowed');
      }

      _validateProfit(partner.profitMargin);

      final updatedPartner = partner.copyWith(
        profitMargin: partner.isAdmin ? 100 : partner.profitMargin,
        createdAt: partner.createdAt ?? oldPartner.createdAt,
      );

      final partnersToValidate = List<PartnerModel>.from(currentPartners);
      partnersToValidate[index] = updatedPartner;

      _validateSecondaryProfitTotal(partnersToValidate);

      String? imagePath = updatedPartner.imagePath;

      if (imageFile != null) {
        imagePath = await LocalImageService.saveImageLocally(imageFile);
      }

      final finalPartner = updatedPartner.copyWith(imagePath: imagePath);

      currentPartners[index] = finalPartner;

      await TaqseetFirestoreServices.saveRecord(
        type: 'partner',
        documentId: finalPartner.id,
        data: finalPartner.toMap(),
      );

      _updateCalculatedState(currentPartners);

      await _syncCalculatedValues();

      return true;
    } catch (error) {
      _emitError(error);
      return false;
    }
  }

  double _roundToNearestFive(double value) {
    return (value / 5).round() * 5.0;
  }

  void _updateCalculatedState(List<PartnerModel> partners) {
    double totalCapital = 0;

    for (final partner in partners) {
      totalCapital += partner.mainCapital;
    }

    if (!_hasProfitBaseline) {
      _profitBaseline = totalCapital;
      _hasProfitBaseline = true;
    }

    final roundedNewCapital = _roundToNearestFive(_homeNewCapital);
    final totalProfit = roundedNewCapital - totalCapital;

    final calculatedPartners = <PartnerModel>[];
    final secondaryPartners = <PartnerModel>[];
    final adminPartners = <PartnerModel>[];

    for (final partner in partners) {
      if (partner.isAdmin) {
        adminPartners.add(partner);
      } else {
        secondaryPartners.add(partner);
      }
    }

    double secondaryNetProfit = 0;

    // حساب نصيب الشركاء الثانويين.
    for (final partner in secondaryPartners) {
      final capitalPercentage = totalCapital > 0
          ? partner.mainCapital / totalCapital
          : 0.0;

      final calculatedProfit =
          totalProfit * capitalPercentage * (partner.profitMargin / 100);

      final roundedPartnerCapital = _roundToNearestFive(
        partner.mainCapital + calculatedProfit,
      );

      final netProfit = roundedPartnerCapital - partner.mainCapital;

      secondaryNetProfit += netProfit;

      calculatedPartners.add(
        partner.copyWith(
          partnersPercentage: capitalPercentage * 100,
          partnerNetProfit: netProfit,
          partnerNewCapital: roundedPartnerCapital,
        ),
      );
    }

    // حساب باقي الربح للأدمن.
    final adminNetProfit = totalProfit - secondaryNetProfit;

    if (adminPartners.isNotEmpty) {
      for (int i = 0; i < adminPartners.length; i++) {
        final partner = adminPartners[i];

        final capitalPercentage = totalCapital > 0
            ? partner.mainCapital / totalCapital
            : 0.0;

        final profit = i == 0 ? adminNetProfit : 0.0;

        calculatedPartners.add(
          partner.copyWith(
            profitMargin: 100,
            partnersPercentage: capitalPercentage * 100,
            partnerNetProfit: profit,
            partnerNewCapital: partner.mainCapital + profit,
          ),
        );
      }
    } else if (calculatedPartners.isNotEmpty) {
      // في حالة عدم وجود أدمن، آخر شريك يتحمل فرق التقريب.
      final lastPartner = calculatedPartners.removeLast();

      final otherPartnersCapital =
          totalCapital + (secondaryNetProfit - lastPartner.partnerNetProfit);

      final remainingCapital = roundedNewCapital - otherPartnersCapital;

      final remainingProfit = remainingCapital - lastPartner.mainCapital;

      calculatedPartners.add(
        lastPartner.copyWith(
          partnerNetProfit: remainingProfit,
          partnerNewCapital: remainingCapital,
        ),
      );
    }

    // ضبط نصيب الأدمن بحيث يكون مجموع رؤوس الأموال
    // مساويًا لرأس المال الجديد بعد التقريب.
    if (adminPartners.isNotEmpty && calculatedPartners.isNotEmpty) {
      double otherPartnersCapital = 0;

      for (final partner in calculatedPartners) {
        if (!partner.isAdmin) {
          otherPartnersCapital += partner.partnerNewCapital;
        }
      }

      final adminIndex = calculatedPartners.indexWhere(
        (partner) => partner.isAdmin,
      );

      if (adminIndex != -1) {
        final admin = calculatedPartners[adminIndex];
        final adminNewCapital = roundedNewCapital - otherPartnersCapital;

        calculatedPartners[adminIndex] = admin.copyWith(
          partnerNetProfit: adminNewCapital - admin.mainCapital,
          partnerNewCapital: adminNewCapital,
        );
      }
    }

    _profitBaseline = totalCapital;
    _hasProfitBaseline = true;

    double totalNetProfit = 0;
    double totalNewPartnerCapital = 0;

    for (final partner in calculatedPartners) {
      totalNetProfit += partner.partnerNetProfit;
      totalNewPartnerCapital += partner.partnerNewCapital;
    }

    debugPrint('========== PARTNER PROFIT CALCULATION ==========');
    debugPrint('Main Capital: $totalCapital');
    debugPrint('Original New Capital: $_homeNewCapital');
    debugPrint('Rounded New Capital: $roundedNewCapital');
    debugPrint('Total Profit: $totalProfit');
    debugPrint('Total Net Profit: $totalNetProfit');
    debugPrint('Total New Partner Capital: $totalNewPartnerCapital');
    debugPrint('Difference: ${roundedNewCapital - totalNewPartnerCapital}');
    debugPrint('================================================');

    if (isClosed) return;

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

  Future<void> _syncCalculatedValues({bool force = false}) async {
    if (isClosed ||
        !_hasHomeCapital ||
        !_hasProfitBaseline ||
        _isProjectOperationInProgress) {
      return;
    }

    if (_isSavingCalculatedValues) {
      _hasPendingCalculatedSync = true;
      return;
    }

    _isSavingCalculatedValues = true;
    _calculatedSyncCompleter = Completer<void>();

    try {
      do {
        _hasPendingCalculatedSync = false;

        if (isClosed || _isProjectOperationInProgress) break;

        final partners = List<PartnerModel>.from(state.partners);

        final localRecords = await TaqseetFirestoreServices.getLocalRecords(
          type: 'partner',
        );

        final localRecordsById = <String, Map<String, dynamic>>{};

        for (final record in localRecords) {
          final id = record['id']?.toString() ?? '';

          if (id.isNotEmpty) {
            localRecordsById[id] = record;
          }
        }

        for (final partner in partners) {
          if (isClosed || _isProjectOperationInProgress) break;

          final oldData = localRecordsById[partner.id];
          final newData = partner.toMap();

          final needsUpdate =
              oldData == null ||
              _partnerCalculatedValuesChanged(oldData, partner);

          if (!needsUpdate) continue;

          await TaqseetFirestoreServices.saveRecord(
            type: 'partner',
            documentId: partner.id,
            data: newData,
          );
        }

        if (isClosed || _isProjectOperationInProgress) break;

        final localSummaryRecords =
            await TaqseetFirestoreServices.getLocalRecords(
              type: 'partner_summary',
            );

        Map<String, dynamic>? oldSummary;

        for (final record in localSummaryRecords) {
          if (record['id']?.toString() == 'application_capital_summary') {
            oldSummary = record;
            break;
          }
        }

        final summaryData = <String, dynamic>{};

        if (oldSummary != null) {
          summaryData.addAll(oldSummary);
        }

        summaryData.remove('id');
        summaryData.remove('type');
        summaryData.remove('createdAt');
        summaryData.remove('updatedAt');

        summaryData.addAll({
          'applicationCapital': state.applicationCapital,
          'homeNewCapital': state.homeNewCapital,
          'totalProfit': state.totalProfit,
          'totalPartnerNetProfit': state.totalPartnerNetProfit,
          'profitBaseline': _profitBaseline,
          'secondaryProfitTotal': secondaryProfitTotal,
          'adminProfitMargin': adminProfitMargin,
        });

        if (_summaryNeedsUpdate(oldSummary, summaryData)) {
          await TaqseetFirestoreServices.savePartnerSummary(data: summaryData);
        }
      } while (_hasPendingCalculatedSync &&
          !isClosed &&
          !_isProjectOperationInProgress);
    } catch (error) {
      _emitError(error);
    } finally {
      _isSavingCalculatedValues = false;

      final completer = _calculatedSyncCompleter;
      _calculatedSyncCompleter = null;

      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  bool _partnerCalculatedValuesChanged(
    Map<String, dynamic> oldData,
    PartnerModel partner,
  ) {
    return (_readAmount(oldData['partnersPercentage']) -
                    partner.partnersPercentage)
                .abs() >
            0.01 ||
        (_readAmount(oldData['partnerNetProfit']) - partner.partnerNetProfit)
                .abs() >
            0.01 ||
        (_readAmount(oldData['partnerNewCapital']) - partner.partnerNewCapital)
                .abs() >
            0.01 ||
        (partner.isAdmin && _readAmount(oldData['profitMargin']) != 100);
  }

  bool _summaryNeedsUpdate(
    Map<String, dynamic>? oldSummary,
    Map<String, dynamic> newSummary,
  ) {
    if (oldSummary == null) return true;

    for (final entry in newSummary.entries) {
      if (!oldSummary.containsKey(entry.key)) return true;

      final oldValue = oldSummary[entry.key];
      final newValue = entry.value;

      if (oldValue is num && newValue is num) {
        if ((oldValue.toDouble() - newValue.toDouble()).abs() > 0.01) {
          return true;
        }
      } else if (oldValue?.toString() != newValue?.toString()) {
        return true;
      }
    }

    return false;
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

  Future<List<Map<String, dynamic>>> _readLocalPartners() async {
    final records = await TaqseetFirestoreServices.getLocalRecords(
      type: 'partner',
    );

    final partners = <PartnerModel>[];

    for (final record in records) {
      final id = record['id']?.toString() ?? '';

      if (id.isEmpty) continue;

      partners.add(PartnerModel.fromMap(record, id: id));
    }

    return records;
  }

  Future<void> _reloadPartnersFromLocal() async {
    await _loadInitialFinancialState();

    final records = await TaqseetFirestoreServices.getLocalRecords(
      type: 'partner',
    );

    final partners = <PartnerModel>[];

    for (final record in records) {
      final id = record['id']?.toString() ?? '';

      if (id.isEmpty) continue;

      partners.add(PartnerModel.fromMap(record, id: id));
    }

    _updateCalculatedState(partners);
    print('========== RELOADED PARTNERS STATE ==========');
    print('Home new capital: ${state.homeNewCapital}');
    print('Application capital: ${state.applicationCapital}');
    print('Total profit: ${state.totalProfit}');
    print('Total partner profit: ${state.totalPartnerNetProfit}');
    print('=============================================');
  }

  Future<String> createNewProject({required double openingCash}) async {
    if (_isProjectOperationInProgress) {
      throw StateError('A project operation is already running.');
    }

    if (!_hasHomeCapital || !_hasProfitBaseline) {
      throw StateError('Financial data is not ready.');
    }

    if (!openingCash.isFinite || openingCash < 0) {
      throw ArgumentError('Invalid opening cash.');
    }

    _isProjectOperationInProgress = true;
    _skipNextProjectStreamEvent = true;

    try {
      await _waitForCalculatedSync();
      _hasPendingCalculatedSync = false;

      final archiveId = await TaqseetFirestoreServices.createNewProject(
        openingCash: openingCash,
      );

      await _reloadPartnersFromLocal();

      return archiveId;
    } catch (error) {
      _skipNextProjectStreamEvent = false;
      rethrow;
    } finally {
      _isProjectOperationInProgress = false;
      _hasPendingCalculatedSync = false;
    }
  }

  Future<void> undoNewProject({required String archiveId}) async {
    if (_isProjectOperationInProgress) {
      throw StateError('A project operation is already running.');
    }

    _isProjectOperationInProgress = true;
    _skipNextProjectStreamEvent = true;

    try {
      await _waitForCalculatedSync();

      _hasPendingCalculatedSync = false;

      await TaqseetFirestoreServices.undoNewProject(archiveId: archiveId);

      await _reloadPartnersFromLocal();
    } catch (error) {
      _skipNextProjectStreamEvent = false;
      rethrow;
    } finally {
      _isProjectOperationInProgress = false;
      _hasPendingCalculatedSync = false;
    }
  }

  Future<List<Map<String, dynamic>>> getProjectArchives() async {
    return TaqseetFirestoreServices.getProjectArchives();
  }

  Future<void> deleteProjectArchives(List<String> archiveIds) async {
    if (archiveIds.isEmpty) return;
    await TaqseetFirestoreServices.deleteProjectArchives(
      archiveIds: archiveIds,
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
