import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:smart_installment_management/features/notifications/data/services/daily_installment_summary_service.dart';

class DailyNotificationHistoryService {
  static CollectionReference<Map<String, dynamic>> _getCollection() {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No authenticated user found.');
    }

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('daily_notifications');
  }

  static String _getTodayKey() {
    final now = DateTime.now();

    return '${now.year}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  static Future<void> saveToday(List<DailyGroupCount> groups) async {
    if (groups.isEmpty) return;

    final dateKey = _getTodayKey();

    final groupsData = groups.map((group) {
      return {
        'groupName': group.groupName,
        'dueTodayCount': group.dueTodayCount,
        'overdueCount': group.overdueCount,
      };
    }).toList();

    await _getCollection().doc(dateKey).set({
      'dateKey': dateKey,
      'groups': groupsData,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<List<Map<String, dynamic>>> getHistory() async {
    final snapshot = await _getCollection()
        .orderBy('dateKey', descending: true)
        .get();

    final result = <Map<String, dynamic>>[];

    for (final document in snapshot.docs) {
      result.add(document.data());
    }

    return result;
  }
}
