import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class CustomerDetailsHeader extends StatelessWidget {
  final CustomerModel customer;
  final Color primaryColor;
  final bool isDark;

  const CustomerDetailsHeader({
    super.key,
    required this.customer,
    required this.primaryColor,
    required this.isDark,
  });

  String get _initials {
    final names = customer.customerName.trim().split(RegExp(r'\s+'));

    if (names.isEmpty || names.first.isEmpty) return 'C';

    if (names.length == 1) {
      return names.first[0].toUpperCase();
    }

    return '${names.first[0]}${names.last[0]}'.toUpperCase();
  }

  String get _phoneNumber1 {
    return customer.phoneNumber1.trim().isNotEmpty
        ? customer.phoneNumber1.trim()
        : customer.customerPhone.trim();
  }

  String get _phoneNumber2 => customer.phoneNumber2.trim();

  Future<void> _copyPhoneNumber(
    BuildContext context,
    String phoneNumber,
  ) async {
    await Clipboard.setData(ClipboardData(text: phoneNumber));

    if (!context.mounted) return;

    final l10n = AppLocalizations.of(context)!;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.phoneNumberCopied),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final hasPhone1 = _phoneNumber1.isNotEmpty;
    final hasPhone2 = _phoneNumber2.isNotEmpty;
    final hasPhone = hasPhone1 || hasPhone2;
    final hasAddress = customer.address.trim().isNotEmpty;
    final imageProvider = LocalImageService.getRecordImageProvider(
      customer.toMap(),
      remoteKey: 'imageUrl',
    );

    return Container(
      width: double.infinity,
      padding: REdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 30.r,
            backgroundColor: primaryColor.withOpacity(0.15),
            backgroundImage: imageProvider,
            child: imageProvider == null
                ? Text(
                    _initials,
                    style: TextStyle(
                      fontSize: 20.sp,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  )
                : null,
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customer.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 20.sp,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                if (hasPhone || hasAddress) ...[
                  SizedBox(height: 3.h),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasPhone)
                        Expanded(
                          child: _buildInfoRow(
                            icon: Icons.phone_outlined,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (hasPhone1)
                                  _buildCopyablePhone(context, _phoneNumber1),
                                if (hasPhone2) ...[
                                  if (hasPhone1) SizedBox(height: 4.h),
                                  _buildCopyablePhone(context, _phoneNumber2),
                                ],
                              ],
                            ),
                          ),
                        ),
                      if (hasAddress) ...[
                        SizedBox(width: 6.h),
                        Expanded(
                          child: _buildInfoRow(
                            icon: Icons.location_on_outlined,
                            child: Text(
                              customer.address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: _infoTextStyle(),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],

                SizedBox(height: 10.h),

                Wrap(
                  spacing: 6.w,
                  runSpacing: 6.h,
                  children: [
                    _badge(
                      customer.groupName,
                      primaryColor.withOpacity(0.12),
                      primaryColor,
                    ),
                    _badge(
                      _statusLabel(appLocalizations),
                      _statusColor(),
                      _statusTextColor(),
                      true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({required IconData icon, required Widget child}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14.r, color: _secondaryColor()),
        SizedBox(width: 6.w),
        Expanded(child: child),
      ],
    );
  }

  TextStyle _infoTextStyle() {
    return TextStyle(
      fontSize: 12.5.sp,
      fontWeight: FontWeight.w600,
      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
      height: 1.3,
    );
  }

  String _statusLabel(AppLocalizations appLocalizations) {
    switch (customer.status.trim().toLowerCase()) {
      case 'paid':
        return appLocalizations.completed;
      case 'overdue':
        return appLocalizations.overdue;
      case 'due':
        return appLocalizations.due;
      case 'unpaid':
        return appLocalizations.unpaid;
      default:
        return customer.status;
    }
  }

  Color _statusColor() {
    switch (customer.status.trim().toLowerCase()) {
      case 'paid':
        return Colors.green.withOpacity(0.12);
      case 'overdue':
        return isDark
            ? ColorManager.redErrorDark.withOpacity(0.12)
            : ColorManager.red.withOpacity(0.12);
      case 'due':
        return ColorManager.warningOrange.withOpacity(0.12);
      case 'unpaid':
        return isDark
            ? ColorManager.unPaidDarkColor.withOpacity(0.12)
            : ColorManager.unPaidLightColor.withOpacity(0.12);
      default:
        return primaryColor.withOpacity(0.12);
    }
  }

  Color _statusTextColor() {
    switch (customer.status.trim().toLowerCase()) {
      case 'paid':
        return isDark ? ColorManager.darkAccentGreen1 : ColorManager.green;
      case 'overdue':
        return isDark ? ColorManager.redErrorDark : ColorManager.red;
      case 'due':
        return ColorManager.warningOrange;
      case 'unpaid':
        return isDark
            ? ColorManager.unPaidDarkColor
            : ColorManager.unPaidLightColor;
      default:
        return primaryColor;
    }
  }

  Widget _badge(
    String text,
    Color backgroundColor,
    Color textColor, [
    bool isStatus = false,
  ]) {
    return Container(
      constraints: BoxConstraints(maxWidth: 150.w),
      padding: REdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border.all(
          color: isStatus ? textColor : Colors.transparent,
          width: 1,
        ),
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12.5.sp,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }

  Color _secondaryColor() {
    return isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
  }

  Color _borderColor() {
    return isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      borderRadius: BorderRadius.circular(14.r),
      border: Border.all(color: _borderColor()),
      boxShadow: isDark
          ? []
          : [
              BoxShadow(
                color: Colors.black.withOpacity(0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
    );
  }

  Widget _buildCopyablePhone(BuildContext context, String phoneNumber) {
    return InkWell(
      onTap: () => _copyPhoneNumber(context, phoneNumber),
      borderRadius: BorderRadius.circular(4.r),
      child: Text(
        phoneNumber,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _infoTextStyle().copyWith(
          decoration: TextDecoration.underline,
          decorationColor: _secondaryColor(),
          decorationThickness: 1.2,
        ),
      ),
    );
  }
}
