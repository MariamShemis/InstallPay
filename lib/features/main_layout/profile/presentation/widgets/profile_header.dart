import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/main_layout/profile/presentation/widgets/user_image_profile.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.name,
    required this.job,
    required this.phoneNumber,
    required this.image,
    required this.onTapWallet,
    required this.onTapCash,
  });

  final String name;
  final String job;
  final String phoneNumber;
  final Widget image;
  final VoidCallback onTapWallet;
  final VoidCallback onTapCash;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final iconColor = isDark
        ? ColorManager.darkAccentGreen1
        : ColorManager.primaryColor;

    final iconBackground = isDark
        ? ColorManager.darkGreenContainer
        : ColorManager.greenOpacity10;

    final iconBorder = isDark
        ? ColorManager.darkAccentGreen.withOpacity(0.35)
        : ColorManager.green.withOpacity(0.20);

    return Container(
      width: double.infinity,
      padding: REdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? ColorManager.darkSurface : ColorManager.white,
        borderRadius: BorderRadius.circular(24.r),
        border: Border.all(
          color: isDark
              ? ColorManager.darkSurfaceVariant
              : ColorManager.blueLightTint,
          width: 1.w,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Column(
        children: [
          UserImageProfile(image: image),
          SizedBox(height: 12.h),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 18.sp,
              fontWeight: FontWeight.bold,
              color: isDark ? ColorManager.white : ColorManager.navyDark,
            ),
          ),
          SizedBox(height: 4.h),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildHeaderAction(
                  icon: Icons.account_balance_wallet_rounded,
                  iconColor: iconColor,
                  backgroundColor: iconBackground,
                  borderColor: iconBorder,
                  onTap: onTapWallet,
                  text: l10n.wallet,
                  colorText: isDark
                      ? ColorManager.darkSlateText
                      : ColorManager.greySecondaryText,
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        job,
                        style: TextStyle(
                          color: isDark
                              ? ColorManager.darkAccentGreen1
                              : ColorManager.primaryColor,
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 8.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (phoneNumber.isNotEmpty) ...[
                            Icon(
                              Icons.phone_rounded,
                              color: isDark
                                  ? ColorManager.darkAccentGreen
                                  : ColorManager.primaryColor,
                              size: 16.sp,
                            ),
                            SizedBox(width: 5.w),
                          ],
                          Flexible(
                            child: Text(
                              phoneNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isDark
                                    ? ColorManager.darkSlateText
                                    : ColorManager.greySecondaryText,
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _buildHeaderAction(
                  icon: Icons.price_change_rounded,
                  iconColor: isDark
                      ? const Color(0xFF60A5FA)
                      : const Color(0xFF2563EB),
                  backgroundColor: isDark
                      ? const Color(0xFF172F49)
                      : const Color(0xFFEAF2FF),
                  borderColor: isDark
                      ? const Color(0xFF172F49)
                      : const Color(0xFFBFDBFE),
                  onTap: onTapCash,
                  text: l10n.installment,
                  colorText: isDark
                      ? ColorManager.darkSlateText
                      : ColorManager.greySecondaryText,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderAction({
    required IconData icon,
    required Color iconColor,
    required Color backgroundColor,
    required Color borderColor,
    required VoidCallback onTap,
    required String text,
    required Color colorText,
  }) {
    return Material(
      color: Colors.transparent,
      child: Column(
        children: [
          Text(
            text,
            style: TextStyle(
              color: colorText,
              fontSize: 10.sp,
              fontWeight: FontWeight.w400,
            ),
          ),
          SizedBox(height: 2.h),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14.r),
            child: Container(
              width: 38.w,
              height: 38.w,
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(color: borderColor, width: 1.w),
              ),
              child: Icon(icon, color: iconColor, size: 23.sp),
            ),
          ),
        ],
      ),
    );
  }
}
