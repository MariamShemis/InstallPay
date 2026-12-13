import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/core/utils/extensions/extensions.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class TrackerTransactionCard extends StatelessWidget {
  final IncomeExpenseModel record;
  final VoidCallback onDelete;
  final VoidCallback onEdit;
  final bool showPhoneNumber;

  const TrackerTransactionCard({
    super.key,
    required this.record,
    required this.onDelete,
    required this.onEdit,
    this.showPhoneNumber = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currency = context.currencySymbol;

    final incomeColor = isDark
        ? ColorManager.darkAccentGreen1
        : ColorManager.green;
    final expenseColor = isDark ? ColorManager.redErrorDark : ColorManager.red;
    final cardColor = isDark ? ColorManager.darkSurface : ColorManager.white;
    final borderColor = isDark
        ? ColorManager.darkSurfaceVariant
        : ColorManager.blueLightTint;
    final iconBackground = isDark
        ? ColorManager.darkSurfaceVariant
        : ColorManager.blueSoftBackground;

    final hasPhone =
        showPhoneNumber && record.phoneNumber?.trim().isNotEmpty == true;
    final hasImage = record.imageUrl?.trim().isNotEmpty == true;

    return Container(
      margin: REdgeInsets.only(bottom: 12),
      padding: REdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(17.r),
        border: Border.all(color: borderColor, width: 1.w),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _TransactionAvatar(
                imagePath: record.imageUrl,
                radius: 22.r,
                backgroundColor: iconBackground,
                iconColor: isDark
                    ? ColorManager.darkAccentGreen
                    : ColorManager.primaryColor,
              ),
              SizedBox(width: 11.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.personName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (hasPhone) ...[
                      SizedBox(height: 3.h),
                      Row(
                        children: [
                          Icon(
                            Icons.phone_outlined,
                            size: 13.r,
                            color: isDark
                                ? ColorManager.darkSlateText
                                : ColorManager.greySecondaryText,
                          ),
                          SizedBox(width: 4.w),
                          Expanded(
                            child: Text(
                              record.phoneNumber!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: onEdit,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.edit_outlined,
                  color: isDark
                      ? ColorManager.darkAccentGreen
                      : ColorManager.primaryColor,
                  size: 21.r,
                ),
              ),
              IconButton(
                onPressed: onDelete,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: isDark ? ColorManager.redErrorDark : ColorManager.red,
                  size: 21.r,
                ),
              ),
            ],
          ),
          SizedBox(height: 13.h),
          Divider(
            height: 1,
            color: isDark
                ? ColorManager.whiteOpacity20
                : ColorManager.greyLight,
          ),
          SizedBox(height: 12.h),
          Row(
            children: [
              if (record.incomeAmount > 0)
                Expanded(
                  child: _AmountInfo(
                    amount:
                        '+${record.incomeAmount.toStringAsFixed(2)} $currency',
                    date: record.incomeDate,
                    color: incomeColor,
                    icon: Icons.north_east_rounded,
                  ),
                ),
              if (record.incomeAmount > 0 && record.expenseAmount > 0)
                SizedBox(width: 12.w),
              if (record.expenseAmount > 0)
                Expanded(
                  child: _AmountInfo(
                    amount:
                        '-${record.expenseAmount.toStringAsFixed(2)} $currency',
                    date: record.expenseDate,
                    color: expenseColor,
                    icon: Icons.south_west_rounded,
                    crossAxisAlignment: CrossAxisAlignment.end,
                  ),
                ),
            ],
          ),
          if (record.reason?.trim().isNotEmpty == true) ...[
            SizedBox(height: 11.h),
            Container(
              width: double.infinity,
              padding: REdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? ColorManager.darkSurfaceVariant
                    : ColorManager.greyLight,
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.notes_outlined,
                    size: 15.r,
                    color: isDark
                        ? ColorManager.darkMutedText
                        : ColorManager.greyDark,
                  ),
                  SizedBox(width: 7.w),
                  Expanded(
                    child: Text(
                      record.reason!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(fontSize: 12.sp),
                    ),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: 2.h),
          Text(
            l10n.transactionDetails,
            style: const TextStyle(fontSize: 0, height: 0),
          ),
        ],
      ),
    );
  }
}

class _AmountInfo extends StatelessWidget {
  final String amount;
  final DateTime? date;
  final Color color;
  final IconData icon;
  final CrossAxisAlignment crossAxisAlignment;

  const _AmountInfo({
    required this.amount,
    required this.date,
    required this.color,
    required this.icon,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        Row(
          mainAxisAlignment: crossAxisAlignment == CrossAxisAlignment.end
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 14.r),
            SizedBox(width: 4.w),
            Flexible(
              child: Text(
                amount,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ),
          ],
        ),
        if (date != null) ...[
          SizedBox(height: 4.h),
          Text(
            DateFormat('dd/MM/yyyy').format(date!),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontSize: 10.sp),
          ),
        ],
      ],
    );
  }
}
class _TransactionAvatar extends StatefulWidget {
  final String? imagePath;
  final double radius;
  final Color backgroundColor;
  final Color iconColor;

  const _TransactionAvatar({
    required this.imagePath,
    required this.radius,
    required this.backgroundColor,
    required this.iconColor,
  });

  @override
  State<_TransactionAvatar> createState() => _TransactionAvatarState();
}

class _TransactionAvatarState extends State<_TransactionAvatar> {
  String? _cachedImagePath;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(covariant _TransactionAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.imagePath != widget.imagePath) {
      _cachedImagePath = null;
      _loadImage();
    }
  }

  Future<void> _loadImage() async {
    final imagePath = widget.imagePath?.trim() ?? '';

    if (imagePath.isEmpty) return;

    if (LocalImageService.isLocalImage(imagePath)) {
      if (LocalImageService.isImageFileAvailable(imagePath)) {
        if (mounted) {
          setState(() {
            _cachedImagePath = imagePath;
          });
        }
      }
      return;
    }

    final savedPath = await LocalImageService.downloadAndSaveImage(
      imagePath,
    );

    if (!mounted || savedPath == null) return;

    setState(() {
      _cachedImagePath = savedPath;
    });
  }

  @override
  Widget build(BuildContext context) {
    final imagePath = _cachedImagePath ?? widget.imagePath?.trim() ?? '';

    ImageProvider<Object>? imageProvider;

    if (imagePath.isNotEmpty) {
      imageProvider = LocalImageService.getImageProvider(imagePath);
    }

    return Container(
      width: widget.radius * 2,
      height: widget.radius * 2,
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      child: imageProvider == null
          ? _buildPlaceholder()
          : Image(
        image: imageProvider,
        fit: BoxFit.cover,
        width: widget.radius * 2,
        height: widget.radius * 2,
        errorBuilder: (context, error, stackTrace) {
          return _buildPlaceholder();
        },
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Center(
      child: Icon(
        Icons.person_outline_rounded,
        color: widget.iconColor,
        size: widget.radius,
      ),
    );
  }
}
