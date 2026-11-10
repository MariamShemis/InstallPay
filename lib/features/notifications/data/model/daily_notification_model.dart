class DailyNotificationGroup {
  final String groupName;
  final int dueTodayCount;
  final int overdueCount;

  const DailyNotificationGroup({
    required this.groupName,
    required this.dueTodayCount,
    required this.overdueCount,
  });

  factory DailyNotificationGroup.fromMap(Map<String, dynamic> map) {
    return DailyNotificationGroup(
      groupName: map['groupName']?.toString() ?? '',
      dueTodayCount: (map['dueTodayCount'] as num?)?.toInt() ?? 0,
      overdueCount: (map['overdueCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class DailyNotificationModel {
  final String dateKey;
  final List<DailyNotificationGroup> groups;

  const DailyNotificationModel({required this.dateKey, required this.groups});

  factory DailyNotificationModel.fromMap(Map<String, dynamic> map) {
    final rawGroups = map['groups'] as List? ?? [];

    final groups = <DailyNotificationGroup>[];

    for (final item in rawGroups) {
      if (item is Map) {
        groups.add(
          DailyNotificationGroup.fromMap(Map<String, dynamic>.from(item)),
        );
      }
    }

    return DailyNotificationModel(
      dateKey: map['dateKey']?.toString() ?? '',
      groups: groups,
    );
  }
}
