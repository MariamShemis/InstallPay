import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/utils/extensions/extensions.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/home/data/model/daily_collection_model.dart';
import 'package:smart_installment_management/features/main_layout/home/presentation/widgets/daily_collection_dialog.dart';
import 'package:smart_installment_management/features/main_layout/home/presentation/widgets/delinquent_customers_dialog.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class FinancialSummarySection extends StatelessWidget {
  final double cashPartner;
  final double outMoney;
  final double trackerBalance;
  final double newCapital;
  final int groupsCount;
  final double monthTarget;
  final double monthCollection;
  final double collectionPercentage;
  final int customersCount;
  final int delinquentCustomersCount;
  final double todayCollection;
  final int todayCustomersCount;
  final List<DailyCollectionModel> dailyCollections;
  final List<CustomerModel> delinquentCustomers;

  const FinancialSummarySection({
    super.key,
    required this.cashPartner,
    required this.outMoney,
    required this.trackerBalance,
    required this.newCapital,
    required this.groupsCount,
    required this.monthTarget,
    required this.monthCollection,
    required this.collectionPercentage,
    required this.customersCount,
    required this.todayCollection,
    required this.todayCustomersCount,
    required this.dailyCollections,
    required this.delinquentCustomersCount,
    required this.delinquentCustomers,
  });

  String _getTodayDate() {
    final now = DateTime.now();

    return '${now.day.toString().padLeft(2, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.year}';
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations appLocalizations = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final currencySymbol = context.currencySymbol;

    return Column(
      children: [
        _buildCapitalHeroCard(
          context,
          newCapital: newCapital,
          cash: cashPartner,
          outMoney: outMoney,
          balance: trackerBalance,
          currency: currencySymbol,
          isDark: isDark,
        ),
        SizedBox(height: 12.h),
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                context,
                title: appLocalizations.cash,
                value: '${cashPartner.toStringAsFixed(2)} $currencySymbol',
                subtitle: "",
                subtitleColor: isDark
                    ? ColorManager.darkAccentGreen1
                    : ColorManager.greenMedium,
                icon: Icons.account_balance_wallet_rounded,
                iconBgColor: isDark
                    ? ColorManager.darkAccentGreen.withOpacity(0.2)
                    : ColorManager.greenAccent.withOpacity(0.4),
                iconColor: isDark
                    ? ColorManager.darkAccentGreen1
                    : ColorManager.primaryColor,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: _buildMetricCard(
                context,
                title: appLocalizations.outMoney,
                value: '${outMoney.toStringAsFixed(2)} $currencySymbol',
                subtitle: "",
                subtitleColor: isDark
                    ? ColorManager.darkMutedText
                    : ColorManager.greySecondaryText,
                icon: Icons.hourglass_top_rounded,
                iconBgColor: isDark
                    ? ColorManager.darkBrownContainer
                    : ColorManager.warningYellow.withOpacity(0.25),
                iconColor: isDark
                    ? ColorManager.warningYellow
                    : ColorManager.lightBrown,
              ),
            ),
          ],
        ),

        SizedBox(height: 12.h),
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                context,
                title: appLocalizations.monthTarget,
                value: '${monthTarget.toStringAsFixed(2)} $currencySymbol',
                subtitle: appLocalizations.onTrack,
                subtitleColor: isDark
                    ? ColorManager.darkAccentGreen1
                    : ColorManager.greenMedium,
                icon: Icons.monetization_on_rounded,
                iconBgColor: isDark
                    ? ColorManager.darkAccentGreen.withOpacity(0.2)
                    : ColorManager.greenAccent.withOpacity(0.4),
                iconColor: isDark
                    ? ColorManager.darkAccentGreen1
                    : ColorManager.primaryColor,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: _buildMetricCard(
                context,
                title: appLocalizations.monthCollection,
                value: '${monthCollection.toStringAsFixed(2)} $currencySymbol',
                subtitle:
                    '${collectionPercentage.toStringAsFixed(1)}% ${appLocalizations.vs_last_month}',
                subtitleColor: isDark
                    ? ColorManager.darkAccentGreen1
                    : ColorManager.greenMedium,
                icon: Icons.analytics_rounded,
                iconBgColor: isDark
                    ? ColorManager.darkSurfaceVariant
                    : ColorManager.blueLightTint,
                iconColor: isDark
                    ? ColorManager.darkSlateText
                    : ColorManager.navyDark,
              ),
            ),
          ],
        ),
        SizedBox(height: 12.h),
        Container(
          width: double.infinity,
          padding: REdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? ColorManager.darkSurface : ColorManager.white,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(
              color: isDark
                  ? ColorManager.darkSurfaceVariant
                  : ColorManager.blueLightTint,
              width: 1.w,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      appLocalizations.todayCollection,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark ? ColorManager.white : null,
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _getTodayDate(),
                        style: textTheme.bodySmall?.copyWith(
                          color: isDark
                              ? ColorManager.darkMutedText
                              : ColorManager.greySecondaryText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(width: 6.w),
                      InkWell(
                        borderRadius: BorderRadius.circular(30.r),
                        onTap: () {
                          DailyCollectionDialog.show(
                            context,
                            collections: dailyCollections,
                            currency: currencySymbol,
                          );
                        },
                        child: Container(
                          padding: REdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: isDark
                                ? ColorManager.darkAccentGreen.withOpacity(0.2)
                                : ColorManager.greenOpacity15,
                            shape: BoxShape.circle,
                            border: isDark
                                ? Border.all(
                                    color: ColorManager.darkAccentGreen1
                                        .withOpacity(0.35),
                                    width: 1.2.w,
                                  )
                                : null,
                          ),
                          child: Icon(
                            Icons.calendar_month_rounded,
                            color: isDark
                                ? ColorManager.darkAccentGreen1
                                : ColorManager.primaryColor,
                            size: 19.sp,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              SizedBox(height: 12.h),
              Row(
                children: [
                  Container(
                    padding: REdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark
                          ? ColorManager.darkAccentGreen.withOpacity(0.2)
                          : ColorManager.greenOpacity15,
                      borderRadius: BorderRadius.circular(20.r),
                      border: isDark
                          ? Border.all(
                              color: ColorManager.darkAccentGreen1.withOpacity(
                                0.35,
                              ),
                              width: 1.2.w,
                            )
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.people_outline_rounded,
                          size: 15.sp,
                          color: isDark
                              ? ColorManager.darkAccentGreen1
                              : ColorManager.primaryColor,
                        ),
                        SizedBox(width: 5.w),
                        Text(
                          '$todayCustomersCount ${appLocalizations.customers}',
                          style: textTheme.bodyMedium?.copyWith(
                            fontSize: 12.sp,
                            color: isDark
                                ? ColorManager.white
                                : ColorManager.primaryColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          '${todayCollection.toStringAsFixed(2)} $currencySymbol',
                          style: textTheme.headlineMedium?.copyWith(
                            fontSize: 20.sp,
                            color: isDark
                                ? ColorManager.darkAccentGreen1
                                : ColorManager.primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: 12.h),
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                context,
                title: appLocalizations.groups,
                value: groupsCount.toString(),
                subtitle: appLocalizations.group,
                subtitleColor: isDark
                    ? ColorManager.darkMutedText
                    : ColorManager.greySecondaryText,
                icon: Icons.bubble_chart_outlined,
                iconBgColor: isDark
                    ? ColorManager.darkSurfaceVariant
                    : ColorManager.blueAccent.withOpacity(0.5),
                iconColor: isDark
                    ? ColorManager.darkSlateText
                    : ColorManager.navyDark,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: _buildMetricCard(
                context,
                title: appLocalizations.customers,
                value: customersCount.toString(),
                subtitle: appLocalizations.customer,
                subtitleColor: isDark
                    ? ColorManager.darkAccentGreen1
                    : ColorManager.greenMedium,
                icon: Icons.people_alt_rounded,
                iconBgColor: isDark
                    ? ColorManager.darkSurfaceVariant
                    : ColorManager.blueAccent.withOpacity(0.5),
                iconColor: isDark
                    ? ColorManager.darkSlateText
                    : ColorManager.navyDark,
              ),
            ),
          ],
        ),
        SizedBox(height: 12.h),
        Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(18.r),
                onTap: () {
                  DelinquentCustomersDialog.show(
                    context,
                    customers: delinquentCustomers,
                  );
                },
                child: _buildMetricCard(
                  context,
                  title: appLocalizations.delinquent,
                  value: delinquentCustomersCount.toString(),
                  subtitle: appLocalizations.overdue_action_required,
                  subtitleColor: colorScheme.error,
                  icon: Icons.warning_amber_rounded,
                  iconBgColor: isDark
                      ? ColorManager.darkRedContainer
                      : ColorManager.redLight,
                  iconColor: colorScheme.error,
                ),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: _buildMetricCard(
                context,
                title: appLocalizations.payOut,
                value: '${trackerBalance.toStringAsFixed(2)} $currencySymbol',
                subtitle: appLocalizations.scheduled_this_week,
                subtitleColor: isDark
                    ? ColorManager.darkMutedText
                    : ColorManager.greySecondaryText,
                icon: Icons.payments_rounded,
                iconBgColor: isDark
                    ? const Color(0xFFB45309).withOpacity(0.15)
                    : const Color(0xFF9C573A).withOpacity(0.2),
                iconColor: isDark
                    ? const Color(0xFFF5BD58)
                    : const Color(0xFF7F4025),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCapitalHeroCard(
    BuildContext context, {
    required double newCapital,
    required double cash,
    required double outMoney,
    required double balance,
    required String currency,
    required bool isDark,
  }) {
    final textTheme = Theme.of(context).textTheme;
    AppLocalizations l10n = AppLocalizations.of(context)!;

    final cashValue = cash.abs();
    final outMoneyValue = outMoney.abs();
    final balanceValue = balance.abs();

    final total = cashValue + outMoneyValue + balanceValue;

    final cashPercentage = total == 0 ? 0.0 : (cashValue / total) * 100;
    final outMoneyPercentage = total == 0 ? 0.0 : (outMoneyValue / total) * 100;
    final balancePercentage = total == 0 ? 0.0 : (balanceValue / total) * 100;

    const cashColor = Color(0xFF34D399);
    const outMoneyColor = Color(0xFFFBBF24);
    const balanceColor = Color(0xFF60A5FA);

    int getFlex(double percentage) {
      return percentage == 0 ? 1 : (percentage * 10).round();
    }

    Widget buildLegend({
      required String title,
      required double percentage,
      required Color color,
    }) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 7.r,
                  height: 7.r,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                SizedBox(width: 4.w),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 10.sp,
                      color: Colors.white.withOpacity(0.8),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 4.h),
            Text(
              '${percentage.toStringAsFixed(1)}%',
              style: textTheme.titleSmall?.copyWith(
                fontSize: 14.sp,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: REdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF15805D), Color(0xFF0F4C3A), Color(0xFF0A2B23)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18.r),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF15805D).withOpacity(0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    color: Colors.white.withOpacity(0.9),
                    size: 19.sp,
                  ),
                  SizedBox(width: 8.w),
                  Text(
                    l10n.newCapital,
                    style: textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Text(
                l10n.totalNetCapital,
                style: textTheme.bodySmall?.copyWith(
                  color: Colors.white70,
                  fontSize: 10.sp,
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    newCapital.toStringAsFixed(2),
                    style: textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontSize: 25.sp,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              SizedBox(width: 6.w),
              Text(
                currency,
                style: textTheme.bodySmall?.copyWith(
                  color: const Color(0xFFA3E6CD),
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          SizedBox(height: 14.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(20.r),
            child: SizedBox(
              height: 9.h,
              child: Row(
                children: [
                  if (total == 0)
                    Expanded(child: Container(color: Colors.white24))
                  else ...[
                    Expanded(
                      flex: getFlex(cashPercentage),
                      child: Container(color: cashColor),
                    ),
                    Expanded(
                      flex: getFlex(outMoneyPercentage),
                      child: Container(color: outMoneyColor),
                    ),
                    Expanded(
                      flex: getFlex(balancePercentage),
                      child: Container(color: balanceColor),
                    ),
                  ],
                ],
              ),
            ),
          ),

          SizedBox(height: 13.h),

          Row(
            children: [
              buildLegend(
                title: l10n.cash,
                percentage: cashPercentage,
                color: cashColor,
              ),
              buildLegend(
                title: l10n.outMoney,
                percentage: outMoneyPercentage,
                color: outMoneyColor,
              ),
              buildLegend(
                title: l10n.payOut,
                percentage: balancePercentage,
                color: balanceColor,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required Color subtitleColor,
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
  }) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: REdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? ColorManager.darkSurface : ColorManager.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: isDark
              ? ColorManager.darkSurfaceVariant
              : ColorManager.blueLightTint,
          width: 1.w,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    fontSize: 13.sp,
                    color: isDark
                        ? ColorManager.darkMutedText
                        : ColorManager.navyText,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(width: 4.w),
              Container(
                width: 32.r,
                height: 32.r,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  shape: BoxShape.circle,
                  border: isDark
                      ? Border.all(
                          color: iconColor.withOpacity(0.35),
                          width: 1.2.w,
                        )
                      : null,
                ),
                child: Icon(icon, size: 17.sp, color: iconColor),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: textTheme.titleMedium?.copyWith(
                fontSize: 18.sp,
                color: isDark ? ColorManager.white : ColorManager.navyDark,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              fontSize: 11.sp,
              color: subtitleColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
