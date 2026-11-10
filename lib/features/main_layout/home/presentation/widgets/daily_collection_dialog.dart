import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/main_layout/home/data/model/daily_collection_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class DailyCollectionDialog {
  static void show(
      BuildContext context, {
        required List<DailyCollectionModel> collections,
        required String currency,
      }) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return _DailyCollectionContent(
          collections: collections,
          currency: currency,
        );
      },
    );
  }
}

class _DailyCollectionContent extends StatefulWidget {
  final List<DailyCollectionModel> collections;
  final String currency;

  const _DailyCollectionContent({
    required this.collections,
    required this.currency,
  });

  @override
  State<_DailyCollectionContent> createState() =>
      _DailyCollectionContentState();
}

class _DailyCollectionContentState extends State<_DailyCollectionContent> {
  DailyCollectionModel? selectedCollection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final primaryColor = isDark
        ? ColorManager.darkAccentGreen1
        : ColorManager.primaryColor;

    return AlertDialog(
      backgroundColor: isDark ? ColorManager.darkSurface : ColorManager.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20.r),
      ),
      title: Row(
        children: [
          Icon(
            Icons.calendar_month_rounded,
            color: primaryColor,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              selectedCollection == null
                  ? l10n.collectionHistory
                  : selectedCollection!.formattedDate,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isDark ? ColorManager.white : ColorManager.navyDark,
              ),
            ),
          ),
          if (selectedCollection != null)
            IconButton(
              onPressed: () {
                setState(() {
                  selectedCollection = null;
                });
              },
              icon: const Icon(Icons.arrow_back_rounded),
            ),
        ],
      ),
      content: SizedBox(
        width: 340.w,
        child: widget.collections.isEmpty
            ? Padding(
          padding: REdgeInsets.all(20),
          child: Text(
            l10n.noCollectionsRecorded,
            textAlign: TextAlign.center,
          ),
        )
            : selectedCollection == null
            ? _buildDatesList(
          theme,
          primaryColor,
          isDark,
          l10n,
        )
            : _buildSelectedDateDetails(
          theme,
          primaryColor,
          isDark,
          l10n,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            l10n.close,
            style: TextStyle(color: primaryColor),
          ),
        ),
      ],
    );
  }

  Widget _buildDatesList(
      ThemeData theme,
      Color primaryColor,
      bool isDark,
      AppLocalizations l10n,
      ) {
    return SizedBox(
      height: 350.h,
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: widget.collections.length,
        separatorBuilder: (_, _) => SizedBox(height: 8.h),
        itemBuilder: (context, index) {
          final collection = widget.collections[index];

          return InkWell(
            borderRadius: BorderRadius.circular(12.r),
            onTap: () {
              setState(() {
                selectedCollection = collection;
              });
            },
            child: Container(
              padding: REdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? ColorManager.darkSurfaceVariant
                    : ColorManager.blueLightTint,
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    color: primaryColor,
                    size: 20.r,
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Text(
                      collection.formattedDate,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${collection.amount.toStringAsFixed(2)} ${widget.currency}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: primaryColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        l10n.customersCount(collection.customersCount),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  SizedBox(width: 4.w),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: theme.hintColor,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSelectedDateDetails(
      ThemeData theme,
      Color primaryColor,
      bool isDark,
      AppLocalizations l10n,
      ) {
    final collection = selectedCollection!;

    return SizedBox(
      height: 350.h,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: REdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? ColorManager.darkSurfaceVariant
                  : ColorManager.greenOpacity15,
              borderRadius: BorderRadius.circular(14.r),
            ),
            child: Column(
              children: [
                Text(
                  l10n.totalCollection,
                  style: theme.textTheme.bodyMedium,
                ),
                SizedBox(height: 6.h),
                Text(
                  '${collection.amount.toStringAsFixed(2)} ${widget.currency}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: primaryColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 10.h),
                Text(
                  l10n.customersCount(collection.customersCount),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 16.h),
          Text(
            l10n.customers,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8.h),
          Expanded(
            child: ListView.separated(
              itemCount: collection.customerNames.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16.r,
                    backgroundColor: isDark
                        ? ColorManager.darkSurfaceVariant
                        : ColorManager.blueLightTint,
                    child: Icon(
                      Icons.person_outline_rounded,
                      size: 18.r,
                      color: primaryColor,
                    ),
                  ),
                  title: Text(
                    collection.customerNames[index],
                    style: theme.textTheme.bodyMedium,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}