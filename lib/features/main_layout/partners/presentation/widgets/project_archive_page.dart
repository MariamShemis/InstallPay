import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/cubit/partner_cubit.dart';

class ProjectArchivePage extends StatefulWidget {
  const ProjectArchivePage({super.key});

  @override
  State<ProjectArchivePage> createState() => _ProjectArchivePageState();
}

class _ProjectArchivePageState extends State<ProjectArchivePage> {
  late Future<List<Map<String, dynamic>>> _archivesFuture;

  bool _isSelectionMode = false;
  bool _isDeleting = false;

  final Set<String> _selectedArchiveIds = {};

  @override
  void initState() {
    super.initState();
    _loadArchives();
  }

  void _loadArchives() {
    _archivesFuture = context.read<PartnerCubit>().getProjectArchives();
  }

  Future<void> _refreshArchives() async {
    setState(() {
      _selectedArchiveIds.clear();
      _isSelectionMode = false;
      _loadArchives();
    });

    await _archivesFuture;
  }

  double _amount(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  DateTime? _date(dynamic value) {
    if (value == null) return null;

    if (value is DateTime) {
      return value;
    }
    // Firebase Timestamp
    if (value is Timestamp) {
      return value.toDate();
    }
    // SQLite encoded DateTime / Timestamp
    if (value is Map) {
      final map = Map<String, dynamic>.from(value);
      final dateValue = map['value'];
      if (dateValue != null) {
        return _date(dateValue);
      }
      return null;
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  String _formatDate(dynamic value, bool isArabic) {
    final date = _date(value);

    if (date == null) {
      return isArabic ? 'غير محدد' : 'Not specified';
    }

    return DateFormat(
      'yyyy/MM/dd  hh:mm a',
      isArabic ? 'ar' : 'en',
    ).format(date);
  }

  Map<String, dynamic> _readArchive(Map<String, dynamic> record) {
    final data = record['data'];

    final archive = data is Map
        ? Map<String, dynamic>.from(data)
        : Map<String, dynamic>.from(record);

    archive['_recordId'] = record['id']?.toString() ?? '';

    return archive;
  }

  List<Map<String, dynamic>> _readPartners(dynamic value) {
    if (value is! List) return [];

    final result = <Map<String, dynamic>>[];

    for (final item in value) {
      if (item is! Map) continue;

      final data = item['data'];

      if (data is Map) {
        result.add(Map<String, dynamic>.from(data));
      } else {
        result.add(Map<String, dynamic>.from(item));
      }
    }

    return result;
  }

  String _archiveId(Map<String, dynamic> archive) {
    final archiveId = archive['archiveId']?.toString();

    if (archiveId != null && archiveId.isNotEmpty) {
      return archiveId;
    }

    return archive['_recordId']?.toString() ?? '';
  }

  DateTime? _archiveDate(Map<String, dynamic> archive) {
    return _date(archive['archivedAt']) ?? _date(archive['endDate']);
  }

  void _toggleSelection(String archiveId) {
    if (archiveId.isEmpty) return;

    setState(() {
      if (_selectedArchiveIds.contains(archiveId)) {
        _selectedArchiveIds.remove(archiveId);
      } else {
        _selectedArchiveIds.add(archiveId);
      }
    });
  }

  Future<void> _deleteSelectedArchives() async {
    if (_selectedArchiveIds.isEmpty || _isDeleting) return;

    final isArabic = Directionality.of(context) == TextDirection.RTL;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isArabic ? 'حذف المشاريع' : 'Delete Projects'),
          content: Text(
            isArabic
                ? 'هل تريد حذف ${_selectedArchiveIds.length} مشروع من الأرشيف؟'
                : 'Delete ${_selectedArchiveIds.length} selected projects?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(isArabic ? 'إلغاء' : 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                isArabic ? 'حذف' : 'Delete',
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);

    try {
      await context.read<PartnerCubit>().deleteProjectArchives(
        _selectedArchiveIds.toList(),
      );

      if (!mounted) return;

      await _refreshArchives();
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isArabic
                ? 'حدث خطأ أثناء حذف الأرشيف'
                : 'Failed to delete archives',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  Widget _buildInfo({
    required BuildContext context,
    required String title,
    required String value,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Expanded(
      child: Container(
        padding: REdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark
              ? ColorManager.darkSurfaceVariant
              : ColorManager.blueSoftBackground,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isDark
                ? ColorManager.whiteOpacity20
                : ColorManager.blueLightTint,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 20.r,
              color: isDark
                  ? ColorManager.darkAccentGreen1
                  : ColorManager.primaryColor,
            ),
            SizedBox(height: 8.h),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.hintColor,
                fontSize: 11.sp,
              ),
            ),
            SizedBox(height: 5.h),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 13.sp,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateRow(
    BuildContext context, {
    required String title,
    required String value,
    required IconData icon,
  }) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Icon(
          icon,
          size: 18.r,
          color: theme.brightness == Brightness.dark
              ? ColorManager.darkAccentGreen1
              : ColorManager.green,
        ),
        SizedBox(width: 8.w),
        Text(
          '$title: ',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildArchiveCard({
    required BuildContext context,
    required Map<String, dynamic> archive,
    required int index,
  }) {
    final theme = Theme.of(context);
    final isArabic = Directionality.of(context) == TextDirection.RTL;

    final archiveId = _archiveId(archive);
    final isSelected = _selectedArchiveIds.contains(archiveId);

    final partners = _readPartners(archive['partners']);

    double mainCapital = 0;
    double newCapital = 0;

    for (final partner in partners) {
      mainCapital += _amount(partner['mainCapital']);
      newCapital += _amount(partner['partnerNewCapital']);
    }

    final previousProjectState = archive['previousProjectState'];

    final startDate =
        archive['startDate'] ??
        (previousProjectState is Map
            ? previousProjectState['started_at']
            : null);

    final endDate = archive['endDate'] ?? archive['archivedAt'];

    final currency = isArabic ? 'ج.م' : 'EGP';

    return InkWell(
      borderRadius: BorderRadius.circular(16.r),
      onTap: () {
        if (_isSelectionMode) {
          _toggleSelection(archiveId);
        } else {
          _showArchiveDetails(archive);
        }
      },
      child: Container(
        margin: REdgeInsets.only(bottom: 14),
        padding: REdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.08)
              : theme.brightness == Brightness.dark
              ? ColorManager.darkSurface
              : ColorManager.white,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.primary
                : theme.brightness == Brightness.dark
                ? ColorManager.darkSurfaceVariant
                : ColorManager.blueLightTint,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (_isSelectionMode) ...[
                  Checkbox(
                    value: isSelected,
                    onChanged: (_) => _toggleSelection(archiveId),
                  ),
                  SizedBox(width: 5.w),
                ],
                Container(
                  width: 38.r,
                  height: 38.r,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontSize: 16.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                Icon(
                  Icons.inventory_2_outlined,
                  color: theme.brightness == Brightness.dark
                      ? ColorManager.darkAccentGreen1
                      : ColorManager.primaryColor,
                  size: 22.r,
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    isArabic
                        ? 'المشروع رقم ${index + 1}'
                        : 'Project ${index + 1}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 14.h),
            _buildDateRow(
              context,
              title: isArabic ? 'بداية المشروع' : 'Project Start',
              value: _formatDate(startDate, isArabic),
              icon: Icons.calendar_today_outlined,
            ),
            SizedBox(height: 10.h),
            _buildDateRow(
              context,
              title: isArabic ? 'نهاية المشروع' : 'Project End',
              value: _formatDate(endDate, isArabic),
              icon: Icons.event_outlined,
            ),
            SizedBox(height: 14.h),
            Row(
              children: [
                _buildInfo(
                  context: context,
                  title: isArabic ? 'رأس المال الأساسي' : 'Main Capital',
                  value: '${mainCapital.toStringAsFixed(2)} $currency',
                  icon: Icons.account_balance_wallet_outlined,
                ),
                SizedBox(width: 10.w),
                _buildInfo(
                  context: context,
                  title: isArabic ? 'رأس المال الجديد' : 'New Capital',
                  value: '${newCapital.toStringAsFixed(2)} $currency',
                  icon: Icons.trending_up,
                ),
              ],
            ),
            SizedBox(height: 10.h),
            Row(
              children: [
                _buildInfo(
                  context: context,
                  title: isArabic ? 'عدد الشركاء' : 'Partners Count',
                  value: partners.length.toString(),
                  icon: Icons.people_outline,
                ),
                const Spacer(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showArchiveDetails(Map<String, dynamic> archive) {
    final isArabic = Directionality.of(context) == TextDirection.RTL;
    final partners = _readPartners(archive['partners']);
    final theme = Theme.of(context);
    final currency = isArabic ? 'ج.م' : 'EGP';

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isArabic ? 'تفاصيل الشركاء' : 'Partners Details'),
          content: SizedBox(
            width: double.maxFinite,
            child: partners.isEmpty
                ? Center(
                    child: Text(
                      isArabic
                          ? 'لا توجد بيانات للشركاء'
                          : 'No partner data found',
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: partners.length,
                    separatorBuilder: (_, __) =>
                        Divider(color: theme.dividerColor, height: 20.h),
                    itemBuilder: (context, index) {
                      final partner = partners[index];

                      final name = partner['name']?.toString().trim();

                      final partnerName = name == null || name.isEmpty
                          ? (isArabic ? 'بدون اسم' : 'Unnamed Partner')
                          : name;

                      final mainCapital = _amount(partner['mainCapital']);

                      final newCapital = _amount(partner['partnerNewCapital']);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            partnerName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 10.h),
                          _buildPartnerDetailRow(
                            title: isArabic
                                ? 'رأس المال الأساسي'
                                : 'Main Capital',
                            value:
                                '${mainCapital.toStringAsFixed(2)} $currency',
                          ),
                          SizedBox(height: 7.h),
                          _buildPartnerDetailRow(
                            title: isArabic
                                ? 'رأس المال الجديد'
                                : 'New Capital',
                            value: '${newCapital.toStringAsFixed(2)} $currency',
                          ),
                        ],
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPartnerDetailRow({
    required String title,
    required String value,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).hintColor,
            ),
          ),
        ),
        SizedBox(width: 8.w),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isArabic = Directionality.of(context) == TextDirection.RTL;

    return Scaffold(
      appBar: AppBar(
        title: Text(isArabic ? 'أرشيف المشاريع' : 'Projects Archive'),
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : ColorManager.black,
          ),
        ),
        actions: [
          if (_isSelectionMode) ...[
            IconButton(
              tooltip: isArabic ? 'إلغاء التحديد' : 'Cancel selection',
              onPressed: _isDeleting
                  ? null
                  : () {
                      setState(() {
                        _isSelectionMode = false;
                        _selectedArchiveIds.clear();
                      });
                    },
              icon: const Icon(Icons.close),
            ),
            IconButton(
              tooltip: isArabic ? 'حذف المحدد' : 'Delete selected',
              onPressed: _selectedArchiveIds.isEmpty || _isDeleting
                  ? null
                  : _deleteSelectedArchives,
              icon: _isDeleting
                  ? SizedBox(
                      width: 20.r,
                      height: 20.r,
                      child: const CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline, color: Colors.red),
            ),
          ] else
            IconButton(
              tooltip: isArabic ? 'تحديد للحذف' : 'Select to delete',
              onPressed: () {
                setState(() {
                  _isSelectionMode = true;
                  _selectedArchiveIds.clear();
                });
              },
              icon: const Icon(Icons.delete_outline, color: ColorManager.red),
            ),
          SizedBox(width: 10.w,),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _archivesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                isArabic
                    ? 'حدث خطأ أثناء تحميل الأرشيف'
                    : 'Failed to load archive',
              ),
            );
          }

          final archives = (snapshot.data ?? []).map(_readArchive).toList();

          archives.sort((first, second) {
            final firstDate = _archiveDate(first);
            final secondDate = _archiveDate(second);

            if (firstDate == null && secondDate == null) return 0;
            if (firstDate == null) return 1;
            if (secondDate == null) return -1;

            return secondDate.compareTo(firstDate);
          });

          if (archives.isEmpty) {
            return Center(
              child: Text(
                isArabic ? 'لا توجد مشاريع في الأرشيف' : 'No archived projects',
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _refreshArchives,
            child: ListView.builder(
              padding: REdgeInsets.all(16),
              itemCount: archives.length,
              itemBuilder: (context, index) {
                return _buildArchiveCard(
                  context: context,
                  archive: archives[index],
                  index: index,
                );
              },
            ),
          );
        },
      ),
    );
  }
}
