import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';

class DailyGroupCount {
  final String groupName;
  int dueTodayCount;
  int overdueCount;

  DailyGroupCount({
    required this.groupName,
    this.dueTodayCount = 0,
    this.overdueCount = 0,
  });
}

class DailyInstallmentSummaryService {
  static const String otherGroupId = '__other__';
  static const String otherGroupTitle = 'Other';

  static Future<List<DailyGroupCount>> calculateSummary() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No authenticated user found.');
    }

    final collection = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('taqseet');

    // Get saved groups directly from Firestore.
    final groupsSnapshot = await collection
        .where('type', isEqualTo: 'group')
        .get(const GetOptions(source: Source.server));

    // Get customers directly from Firestore.
    final customersSnapshot = await collection
        .where('type', isEqualTo: 'customer')
        .get(const GetOptions(source: Source.server));

    final savedGroups = <_SavedGroup>[];

    for (final document in groupsSnapshot.docs) {
      if (document.id == otherGroupId) continue;

      savedGroups.add(
        _SavedGroup(
          id: document.id,
          title: document.data()['groupTitle']?.toString() ?? '',
        ),
      );
    }

    final Map<String, DailyGroupCount> results = {};

    for (final group in savedGroups) {
      results[group.id] = DailyGroupCount(groupName: group.title);
    }

    final otherCount = DailyGroupCount(groupName: otherGroupTitle);

    for (final document in customersSnapshot.docs) {
      final customer = CustomerModel.fromMap(
        document.data(),
        documentId: document.id,
      );

      // Ignore customers who completed their contracts.
      if (customer.remainingValue <= 0) continue;

      final groupId = _getCustomerGroupId(
        customer: customer,
        savedGroups: savedGroups,
      );

      DailyGroupCount counter;

      if (groupId == null) {
        counter = otherCount;
      } else {
        counter = results[groupId]!;
      }

      bool hasDueToday = false;
      bool hasOverdue = false;

      // Check unpaid down payment using contract date.
      if (customer.downPayment > 0 && !customer.isDownPaymentPaid) {
        final status = PaymentStatusHelper.statusForDate(customer.contractDate);

        if (status == PaymentStatusHelper.due) {
          hasDueToday = true;
        } else if (status == PaymentStatusHelper.overdue) {
          hasOverdue = true;
        }
      }

      // Check all remaining installments.
      for (final installment in customer.schedule) {
        final status = PaymentStatusHelper.installmentStatus(installment);

        if (status == PaymentStatusHelper.due) {
          hasDueToday = true;
        } else if (status == PaymentStatusHelper.overdue) {
          hasOverdue = true;
        }
      }

      // Count each customer only once in each category.
      if (hasDueToday) {
        counter.dueTodayCount++;
      }

      if (hasOverdue) {
        counter.overdueCount++;
      }
    }

    final summary = <DailyGroupCount>[];

    for (final group in results.values) {
      if (group.dueTodayCount > 0 || group.overdueCount > 0) {
        summary.add(group);
      }
    }

    if (otherCount.dueTodayCount > 0 || otherCount.overdueCount > 0) {
      summary.add(otherCount);
    }

    return summary;
  }

  static String? _getCustomerGroupId({
    required CustomerModel customer,
    required List<_SavedGroup> savedGroups,
  }) {
    // Match by group ID first.
    if (customer.groupId.isNotEmpty) {
      for (final group in savedGroups) {
        if (customer.groupId == group.id) {
          return group.id;
        }
      }

      // An unknown group ID means the customer belongs to Other.
      return null;
    }

    // If group ID is empty, try matching by group name.
    final customerGroupName = customer.groupName.trim().toLowerCase();

    if (customerGroupName.isNotEmpty) {
      for (final group in savedGroups) {
        if (customerGroupName == group.title.trim().toLowerCase()) {
          return group.id;
        }
      }
    }

    return null;
  }

  static String buildNotificationBody(List<DailyGroupCount> groups) {
    final buffer = StringBuffer();

    for (final group in groups) {
      final parts = <String>[];

      if (group.overdueCount > 0) {
        final count = group.overdueCount;
        parts.add('$count overdue ${count == 1 ? 'customer' : 'customers'}');
      }

      if (group.dueTodayCount > 0) {
        final count = group.dueTodayCount;
        parts.add('$count ${count == 1 ? 'customer' : 'customers'} due today');
      }

      if (parts.isNotEmpty) {
        buffer.writeln('${group.groupName}: ${parts.join(' - ')}');
      }
    }

    return buffer.toString().trim();
  }
}

class _SavedGroup {
  final String id;
  final String title;

  const _SavedGroup({required this.id, required this.title});
}
