import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/services/cloudinary_services.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';

import 'tracker_expense_state.dart';

class TrackerExpenseCubit extends Cubit<TrackerExpenseState> {
  TrackerExpenseCubit() : super(TrackerExpenseInitial());

  List<IncomeExpenseModel> _records = [];

  void loadRecords() {
    emit(TrackerExpenseLoading());

    TaqseetFirestoreServices.recordsStream(type: 'tracker').listen(
      (snapshot) {
        _records = snapshot.docs.map((doc) {
          return IncomeExpenseModel.fromMap(doc.id, doc.data());
        }).toList();

        _records.sort((a, b) {
          final aDate = a.incomeDate ?? a.expenseDate ?? DateTime(2000);
          final bDate = b.incomeDate ?? b.expenseDate ?? DateTime(2000);
          return bDate.compareTo(aDate);
        });

        emit(TrackerExpenseLoaded(_records));
      },
      onError: (error) {
        emit(TrackerExpenseError(error.toString()));
      },
    );
  }

  Future<void> addRecord({
    required IncomeExpenseModel record,
    File? image,
  }) async {
    await _saveRecord(record: record, image: image);
  }

  Future<void> updateRecord({
    required IncomeExpenseModel record,
    File? image,
  }) async {
    await _saveRecord(record: record, image: image);
  }

  Future<void> _saveRecord({
    required IncomeExpenseModel record,
    File? image,
  }) async {
    emit(TrackerExpenseActionLoading(_records));

    try {
      String? imageUrl = record.imageUrl;

      if (image != null) {
        imageUrl = await CloudinaryServices.uploadImage(image);
      }

      final updatedRecord = IncomeExpenseModel(
        id: record.id,
        personName: record.personName,
        phoneNumber: record.phoneNumber,
        reason: record.reason,
        incomeAmount: record.incomeAmount,
        incomeDate: record.incomeDate,
        expenseAmount: record.expenseAmount,
        expenseDate: record.expenseDate,
        imageUrl: imageUrl,
      );

      await TaqseetFirestoreServices.saveRecord(
        type: 'tracker',
        documentId: record.id.isEmpty ? null : record.id,
        data: updatedRecord.toMap(),
      );
    } catch (error) {
      emit(TrackerExpenseError(error.toString()));
      emit(TrackerExpenseLoaded(_records));
      rethrow;
    }
  }

  Future<void> deleteRecord(String id) async {
    try {
      await TaqseetFirestoreServices.deleteRecord(documentId: id);
    } catch (error) {
      emit(TrackerExpenseError(error.toString()));
    }
  }
}
