import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/group_details/data/cubit/bulk_installment_payment_cubit.dart';
import 'package:smart_installment_management/features/group_details/data/cubit/bulk_installment_payment_state.dart';
import 'package:smart_installment_management/features/group_details/data/services/bulk_installment_payment_service.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class BulkInstallmentPaymentPage extends StatelessWidget {
  final List<BulkInstallmentCandidate> candidates;
  final String currency;
  final String groupName;

  const BulkInstallmentPaymentPage({
    super.key,
    required this.candidates,
    required this.currency,
    required this.groupName,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => BulkInstallmentPaymentCubit(candidates: candidates),
      child: _BulkInstallmentPaymentView(
        currency: currency,
        groupName: groupName,
      ),
    );
  }
}

class _BulkInstallmentPaymentView extends StatelessWidget {
  final String currency;
  final String groupName;

  const _BulkInstallmentPaymentView({
    required this.currency,
    required this.groupName,
  });

  String _date(DateTime date) {
    return DateFormat('dd/MM/yyyy').format(date);
  }

  String _amount(double value) {
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;
    final accentColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.bulkInstallmentPayment),
        centerTitle: true,
      ),
      body: SafeArea(
        child: BlocConsumer<BulkInstallmentPaymentCubit, BulkInstallmentPaymentState>(
          listener: (context, state) {
            if (state is BulkInstallmentPaymentError) {
              final message = state.message.contains('select at least one')
                  ? l10n.bulkSelectAtLeastOne
                  : state.message.contains('amounts are invalid')
                  ? l10n.bulkInvalidAmounts
                  : l10n.operationFailed;

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(message), backgroundColor: Colors.red),
              );
            }
          },
          builder: (context, state) {
            if (state is BulkInstallmentPaymentCompleted) {
              return _buildCompleted(context, state);
            }

            if (state is BulkInstallmentPaymentProcessing) {
              return _buildProcessing(context, state);
            }

            if (state is! BulkInstallmentPaymentReady) {
              return const Center(child: CircularProgressIndicator());
            }

            final cubit = context.read<BulkInstallmentPaymentCubit>();

            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: REdgeInsets.fromLTRB(16, 12, 16, 16),
                    children: [
                      Container(
                        padding: REdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: accentColor.withOpacity(isDark ? 0.12 : 0.08),
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: accentColor.withOpacity(0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.groups_rounded,
                              color: accentColor,
                              size: 24.r,
                            ),
                            SizedBox(width: 10.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    groupName,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  SizedBox(height: 2.h),
                                  Text(
                                    l10n.bulkPaymentInstructions,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 14.h),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.bulkEligibleCustomers,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: REdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20.r),
                            ),
                            child: Text(
                              '${state.selectedCount} / ${state.items.length}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: accentColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 10.h),
                      if (state.items.isEmpty)
                        Center(
                          child: Padding(
                            padding: REdgeInsets.all(30),
                            child: Text(l10n.bulkNoDueInstallments),
                          ),
                        )
                      else
                        ...state.items.map((item) {
                          final customer = item.candidate.customer;
                          final isEditable =
                              item.isSelected && !item.candidate.isDownPayment;

                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: REdgeInsets.only(bottom: 10),
                            padding: REdgeInsets.fromLTRB(8, 10, 12, 10),
                            decoration: BoxDecoration(
                              color: item.isSelected
                                  ? theme.cardColor
                                  : theme.cardColor.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(14.r),
                              border: Border.all(
                                color: item.isSelected
                                    ? accentColor.withOpacity(0.45)
                                    : theme.dividerColor.withOpacity(0.35),
                                width: item.isSelected ? 1.2.w : 1.w,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // الصف الأول: Checkbox + اسم العميل + المبلغ المتبقي
                                Row(
                                  children: [
                                    SizedBox(
                                      height: 32.r,
                                      width: 36.r,
                                      child: Checkbox(
                                        value: item.isSelected,
                                        activeColor: accentColor,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            4.r,
                                          ),
                                        ),
                                        onChanged: (value) {
                                          cubit.toggleCustomer(
                                            customerId: customer.id,
                                            installmentIndex:
                                                item.candidate.installmentIndex,
                                            selected: value ?? false,
                                          );
                                        },
                                      ),
                                    ),
                                    SizedBox(width: 4.w),
                                    Expanded(
                                      child: Text(
                                        customer.customerName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ),
                                    SizedBox(width: 8.w),
                                    Text(
                                      '${_amount(item.candidate.remainingAmount)} $currency',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: accentColor,
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ],
                                ),

                                SizedBox(height: 6.h),
                                Padding(
                                  padding: REdgeInsetsDirectional.only(
                                    start: 40,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.calendar_month_outlined,
                                        size: 16.r,
                                        color: theme.hintColor,
                                      ),
                                      SizedBox(width: 4.w),
                                      Text(
                                        '${item.candidate.isDownPayment ? l10n.downPayment : l10n.installmentDueDate}: ${_date(item.candidate.dueDate)}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(fontSize: 13.5.sp),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(height: 8.h),
                                Padding(
                                  padding: REdgeInsetsDirectional.only(
                                    start: 40,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              l10n.paymentAmount,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            SizedBox(height: 3.h),
                                            Text(
                                              '${l10n.maximumAmount}: ${_amount(item.candidate.remainingAmount)} $currency',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: theme.hintColor,
                                                    fontSize: 11.5.sp,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(width: 8.w),
                                      SizedBox(
                                        width: 108.w,
                                        child: TextFormField(
                                          key: ValueKey(
                                            '${customer.id}_${item.candidate.installmentIndex}',
                                          ),
                                          initialValue: _amount(
                                            item.paymentAmount,
                                          ),
                                          enabled: isEditable,
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                              ),
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13.sp,
                                              ),
                                          decoration: InputDecoration(
                                            isDense: true,
                                            suffixText: currency,
                                            suffixStyle: theme
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  fontSize: 11.sp,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                            contentPadding:
                                                REdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 7,
                                                ),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10.r),
                                            ),
                                          ),
                                          onChanged: (value) {
                                            final amount = double.tryParse(
                                              value,
                                            );
                                            if (amount == null) return;

                                            cubit.updatePaymentAmount(
                                              customerId: customer.id,
                                              installmentIndex: item
                                                  .candidate
                                                  .installmentIndex,
                                              amount: amount,
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
                Container(
                  padding: REdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: BoxDecoration(
                    color: theme.scaffoldBackgroundColor,
                    border: Border(
                      top: BorderSide(
                        color: theme.dividerColor.withOpacity(0.3),
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.selectedCustomersCount,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          Text(
                            '${state.selectedCount}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 6.h),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.totalPayment,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Text(
                            '${_amount(state.totalAmount)} $currency',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: accentColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12.h),
                      SizedBox(
                        width: double.infinity,
                        height: 48.h,
                        child: ElevatedButton.icon(
                          onPressed: state.selectedCount == 0
                              ? null
                              : () {
                                  cubit.processPayments(
                                    paymentDate: DateTime.now(),
                                  );
                                },
                          icon: const Icon(Icons.payment_rounded),
                          label: Text(l10n.confirmPayment),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentColor,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildProcessing(
    BuildContext context,
    BulkInstallmentPaymentProcessing state,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final progress = state.totalCount == 0
        ? 0.0
        : state.currentIndex / state.totalCount;

    return Padding(
      padding: REdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            SizedBox(height: 24.h),
            Text(
              l10n.bulkProcessingPayments,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 12.h),
            Text(
              '${state.currentIndex} ${l10n.ofLabel} ${state.totalCount}',
              style: theme.textTheme.bodyMedium,
            ),
            SizedBox(height: 16.h),
            LinearProgressIndicator(value: progress),
            SizedBox(height: 16.h),
            Text('${l10n.successfulOperations}: ${state.succeededCount}'),
            Text('${l10n.failedOperations}: ${state.failedCount}'),
          ],
        ),
      ),
    );
  }

  Widget _buildCompleted(
    BuildContext context,
    BulkInstallmentPaymentCompleted state,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Center(
      child: SingleChildScrollView(
        padding: REdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              state.failedCount == 0
                  ? Icons.check_circle_outline_rounded
                  : Icons.info_outline_rounded,
              size: 72.r,
              color: state.failedCount == 0 ? Colors.green : Colors.orange,
            ),
            SizedBox(height: 16.h),
            Text(
              l10n.bulkPaymentsCompleted,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 20.h),
            _ResultRow(
              title: l10n.successfulOperations,
              value: '${state.succeededCount}',
              color: Colors.green,
            ),
            _ResultRow(
              title: l10n.failedOperations,
              value: '${state.failedCount}',
              color: Colors.red,
            ),
            _ResultRow(
              title: l10n.totalAmountPaid,
              value: '${_amount(state.totalPaid)} $currency',
              color: theme.colorScheme.primary,
            ),
            if (state.failedCustomers.isNotEmpty) ...[
              SizedBox(height: 16.h),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  l10n.bulkFailedCustomers,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(height: 8.h),
              ...state.failedCustomers.map(
                (name) => Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: REdgeInsets.only(bottom: 5),
                    child: Text(name),
                  ),
                ),
              ),
            ],
            SizedBox(height: 24.h),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.backToGroup),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  final String title;
  final String value;
  final Color color;

  const _ResultRow({
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: REdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(child: Text(title, style: theme.textTheme.bodyMedium)),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
