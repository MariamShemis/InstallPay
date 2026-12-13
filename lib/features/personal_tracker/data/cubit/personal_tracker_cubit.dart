
import 'dart:async';
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';

import 'personal_tracker_state.dart';

class PersonalTrackerCubit extends Cubit<PersonalTrackerState> {
  PersonalTrackerCubit() : super(PersonalTrackerInitial());

  static const String _recordType = 'personal_tracker';

  List<IncomeExpenseModel> _records = [];

  StreamSubscription<List<Map<String, dynamic>>>? _recordsSubscription;

  bool _isActionRunning = false;

  void _sortRecords() {
    _records.sort((a, b) {
      final aDate = a.incomeDate ?? a.expenseDate ?? DateTime(2000);
      final bDate = b.incomeDate ?? b.expenseDate ?? DateTime(2000);

      return bDate.compareTo(aDate);
    });
  }

  void loadRecords() {
    if (isClosed) return;

    _recordsSubscription?.cancel();

    emit(PersonalTrackerLoading());

    try {
      _recordsSubscription = TaqseetFirestoreServices.localRecordsStream(
        type: _recordType,
      ).listen(
            (records) {
          if (isClosed) return;

          _records = records.map((data) {
            final id = data['id']?.toString() ?? '';

            return IncomeExpenseModel.fromMap(id, data);
          }).toList();

          _sortRecords();

          if (!_isActionRunning) {
            emit(PersonalTrackerLoaded(List.from(_records)));
          }
        },
        onError: (error) {
          if (!isClosed) {
            emit(PersonalTrackerError(error.toString()));
          }
        },
      );
    } catch (error) {
      if (!isClosed) {
        emit(PersonalTrackerError(error.toString()));
      }
    }
  }

  Future<void> addRecord({
    required IncomeExpenseModel record,
    File? image,
  }) async {
    await _saveRecord(
      record: record,
      image: image,
      isEditing: false,
    );
  }

  Future<void> updateRecord({
    required IncomeExpenseModel record,
    File? image,
  }) async {
    if (record.id.trim().isEmpty) {
      throw Exception('Record ID is empty. Cannot update record.');
    }

    await _saveRecord(
      record: record,
      image: image,
      isEditing: true,
    );
  }

  Future<void> _saveRecord({
    required IncomeExpenseModel record,
    required bool isEditing,
    File? image,
  }) async {
    if (_isActionRunning) return;

    _isActionRunning = true;

    if (!isClosed) {
      emit(PersonalTrackerActionLoading(List.from(_records)));
    }

    try {
      final String? imageUrl = image != null
          ? await LocalImageService.saveImageLocally(image)
          : record.imageUrl;

      final updatedRecord = IncomeExpenseModel(
        id: record.id,
        personName: record.personName.trim(),
        phoneNumber: record.phoneNumber,
        reason: record.reason,
        incomeAmount: record.incomeAmount,
        incomeDate: record.incomeDate,
        expenseAmount: record.expenseAmount,
        expenseDate: record.expenseDate,
        imageUrl: imageUrl,
      );

      await TaqseetFirestoreServices.saveRecord(
        type: _recordType,
        documentId: isEditing ? record.id : null,
        data: updatedRecord.toMap(),
      );
    } catch (error) {
      if (!isClosed) {
        emit(PersonalTrackerError(error.toString()));
        emit(PersonalTrackerLoaded(List.from(_records)));
      }

      rethrow;
    } finally {
      _isActionRunning = false;
    }
  }

  Future<void> deleteRecord(String id) async {
    if (_isActionRunning) return;

    if (id.trim().isEmpty) {
      throw Exception('Record ID is empty. Cannot delete record.');
    }

    _isActionRunning = true;

    if (!isClosed) {
      emit(PersonalTrackerActionLoading(List.from(_records)));
    }

    try {
      final localRecord = await TaqseetFirestoreServices.getLocalRecord(
        documentId: id,
      );

      if (localRecord == null) {
        throw Exception('Record not found.');
      }

      if (localRecord['type']?.toString() != _recordType) {
        throw Exception(
          'This record does not belong to personal tracker.',
        );
      }

      await TaqseetFirestoreServices.deleteRecord(
        documentId: id,
        type: _recordType,
      );

      _records.removeWhere((record) => record.id == id);

      if (!isClosed) {
        emit(PersonalTrackerLoaded(List.from(_records)));
      }
    } catch (error) {
      if (!isClosed) {
        emit(PersonalTrackerError(error.toString()));
        emit(PersonalTrackerLoaded(List.from(_records)));
      }

      rethrow;
    } finally {
      _isActionRunning = false;
    }
  }
  Future<void> deleteAllRecords() async {
    if (_isActionRunning || _records.isEmpty) return;

    _isActionRunning = true;

    emit(PersonalTrackerActionLoading(List.from(_records)));

    try {
      final recordsToDelete = List<IncomeExpenseModel>.from(_records);

      for (final record in recordsToDelete) {
        if (record.id.trim().isEmpty) continue;

        final localRecord =
        await TaqseetFirestoreServices.getLocalRecord(
          documentId: record.id,
        );

        if (localRecord == null) continue;

        if (localRecord['type']?.toString() != _recordType) {
          continue;
        }

        await TaqseetFirestoreServices.deleteRecord(
          documentId: record.id,
          type: _recordType,
        );
      }

      _records.clear();

      if (!isClosed) {
        emit(PersonalTrackerLoaded([]));
      }
    } catch (error) {
      if (!isClosed) {
        emit(PersonalTrackerError(error.toString()));
        emit(PersonalTrackerLoaded(List.from(_records)));
      }

      rethrow;
    } finally {
      _isActionRunning = false;
    }
  }

  @override
  Future<void> close() async {
    await _recordsSubscription?.cancel();
    return super.close();
  }
}
