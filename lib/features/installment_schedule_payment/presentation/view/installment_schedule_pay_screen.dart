import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/firebase/firebase_auth_services.dart';
import 'package:smart_installment_management/core/utils/extensions/extensions.dart';
import 'package:smart_installment_management/core/utils/helper/payment_status_helper.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/data/cubit/installment_payment_cubit.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/data/cubit/installment_payment_state.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/data/services/customer_pdf_service.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/presentation/widgets/edit_payment_dialog.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/presentation/widgets/installment_pay_bottom_bar.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/presentation/widgets/installment_pay_header.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/presentation/widgets/installment_pay_progress.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/presentation/widgets/installment_pay_summary.dart';
import 'package:smart_installment_management/features/installment_schedule_payment/presentation/widgets/installment_schedule_list.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class InstallmentSchedulePayScreen extends StatefulWidget {
  final CustomerModel customer;

  const InstallmentSchedulePayScreen({super.key, required this.customer});

  @override
  State<InstallmentSchedulePayScreen> createState() =>
      _InstallmentSchedulePayScreenState();
}

class _InstallmentSchedulePayScreenState
    extends State<InstallmentSchedulePayScreen> {
  int _selectedIndex = 0;
  late final InstallmentPaymentCubit _paymentCubit;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _paymentCubit = context.read<InstallmentPaymentCubit>();
    _autoSelectFirstUnpaid();
    _paymentCubit.refreshCustomer();
  }

  @override
  void dispose() {
    // The Route owns InstallmentPaymentCubit.
    // Do not close it from this screen.
    super.dispose();
  }

  Future<void> _showEditPaymentDialog(
    int index,
    double currentAmount,
    String currentDate,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final primaryColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;
    final cardColor = isDark ? ColorManager.darkSurface : ColorManager.white;
    final boxColor = isDark
        ? ColorManager.darkSurfaceVariant
        : ColorManager.blueSoftBackground;
    final textColor = isDark ? ColorManager.white : ColorManager.navyText;
    final secondaryColor = isDark
        ? ColorManager.darkMutedText
        : ColorManager.greyDark;
    final borderColor = isDark
        ? ColorManager.whiteOpacity20
        : ColorManager.blueLightTint;

    final parsedDate = PaymentStatusHelper.parseDate(currentDate);
    final selectedDate = parsedDate ?? DateTime.now();

    final result = await showDialog<(double, DateTime)>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (dialogContext) => EditPaymentDialog(
        initialAmount: currentAmount,
        initialDate: selectedDate,
        l10n: l10n,
        isDark: isDark,
        primaryColor: primaryColor,
        cardColor: cardColor,
        boxColor: boxColor,
        textColor: textColor,
        secondaryColor: secondaryColor,
        borderColor: borderColor,
      ),
    );

    if (!mounted || result == null) return;

    await _paymentCubit.editPaymentAmount(
      selectedIndex: index,
      newAmount: result.$1,
      newPaymentDate: result.$2,
    );
  }

  void _autoSelectFirstUnpaid() {
    final customer = _paymentCubit.customer;
    if (customer.downPayment > 0 && !customer.isDownPaymentPaid) {
      _selectedIndex = 0;
      return;
    }

    final hasDownPayment = customer.downPayment > 0;
    for (int i = 0; i < customer.schedule.length; i++) {
      final installment = customer.schedule[i];
      if (installment.remainingAmount > 0.001 &&
          installment.amount > 0.001 &&
          !_isFutureDate(installment.dueDate)) {
        _selectedIndex = hasDownPayment ? i + 1 : i;
        return;
      }
    }

    for (int i = 0; i < customer.schedule.length; i++) {
      final installment = customer.schedule[i];
      if (installment.remainingAmount > 0.001 && installment.amount > 0.001) {
        _selectedIndex = hasDownPayment ? i + 1 : i;
        return;
      }
    }
    _selectedIndex = 0;
  }

  bool _isFutureDate(String date) {
    final parsedDate = _parseDate(date);
    if (parsedDate == null) return false;
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    return parsedDate.isAfter(todayOnly);
  }

  DateTime? _parseDate(String value) {
    final date = value.trim();
    if (date.isEmpty) return null;
    final parsed = DateTime.tryParse(date);
    if (parsed != null) return DateTime(parsed.year, parsed.month, parsed.day);

    final parts = date.split('/');
    if (parts.length == 3) {
      final day = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final year = int.tryParse(parts[2]);
      if (day != null && month != null && year != null) {
        return DateTime(year, month, day);
      }
    }
    return null;
  }

  Future<void> _confirmArchiveCustomer(CustomerModel customer) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isArabic ? 'أرشفة العميل' : 'Archive Customer'),
          content: Text(
            isArabic
                ? 'هل أنت متأكد أنك تريد نقل ${customer.customerName} إلى الأرشيف؟'
                : 'Are you sure you want to archive ${customer.customerName}?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: Text(
                isArabic ? 'إلغاء' : 'Cancel',
                style: TextStyle(
                  color: isDark ? ColorManager.redErrorDark : ColorManager.red,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: Text(
                isArabic ? 'أرشفة' : 'Archive',
                style: TextStyle(
                  color: isDark
                      ? ColorManager.darkAccentGreen
                      : ColorManager.primaryColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    try {
      await _paymentCubit.archiveCustomer();

      if (!mounted) return;

      UiUtils.showToast(
        isArabic ? 'تمت أرشفة العميل بنجاح' : 'Customer archived successfully',
        backgroundColor: Colors.green,
      );
    } catch (error) {
      if (!mounted) return;

      UiUtils.showError(
        context,
        isArabic ? 'تعذرت أرشفة العميل' : 'Could not archive customer',
      );
    }
  }

  Future<void> _generateCustomerPdf(CustomerModel customer) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final currency = context.currencySymbolWithoutListening;

    try {
      UiUtils.showLoading(context);
      final investor = await FirebaseAuthServices.getCurrentUser();
      if (!mounted) return;
      if (investor == null) {
        UiUtils.hideLoading(context);
        UiUtils.showError(
          context,
          isArabic
              ? 'لم يتم العثور على بيانات صاحب الحساب'
              : 'Account owner information was not found',
        );
        return;
      }

      await CustomerPdfService.generateAndPrint(
        customer: customer,
        investor: investor,
        currency: currency,
        isArabic: isArabic,
      );
      if (!mounted) return;
      UiUtils.hideLoading(context);
    } catch (error) {
      if (!mounted) return;
      UiUtils.hideLoading(context);
      UiUtils.showError(
        context,
        isArabic ? 'تعذر إنشاء تقرير PDF' : 'Could not generate PDF report',
      );
      debugPrint('Generate customer PDF error: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;
    final currency = context.currencySymbol;

    return BlocProvider.value(
      value: _paymentCubit,
      child: BlocConsumer<InstallmentPaymentCubit, InstallmentPaymentState>(
        listener: (context, state) {
          if (state is InstallmentPaymentLoading) {
            UiUtils.showLoading(context);
            return;
          }
          if (state is InstallmentPaymentSuccess) {
            UiUtils.hideLoading(context);

            if (!mounted) return;
            _hasChanges = true;
            setState(() {});

            final isArabic =
                Localizations.localeOf(context).languageCode == 'ar';

            if (state.customer.isArchived &&
                state.customer.archiveReason == 'manual') {
              UiUtils.showToast(
                isArabic
                    ? 'تمت أرشفة العميل بنجاح'
                    : 'Customer archived successfully',
                backgroundColor: Colors.green,
              );
            } else if (state.customer.isCompleted) {
              UiUtils.showToast(
                isArabic
                    ? 'تم دفع كامل المبلغ، وتم نقل العميل إلى الأرشيف'
                    : 'Full payment completed. Customer moved to archive.',
                backgroundColor: Colors.green,
              );
            } else {
              UiUtils.showToast(l10n.paymentRecordedSuccessfully);
            }

            return;
          }
          if (state is InstallmentPaymentError) {
            UiUtils.hideLoading(context);
            if (!mounted) return;
            UiUtils.showError(context, state.message);
          }
        },
        builder: (context, state) {
          final currentCustomer = state is InstallmentPaymentSuccess
              ? state.customer
              : state is InstallmentPaymentCustomerRefreshed
              ? state.customer
              : _paymentCubit.customer;

          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop && mounted) {
                Navigator.pop(
                  context,
                  _hasChanges ? currentCustomer : null,
                );
              }
            },
            child: Scaffold(
              appBar: AppBar(
                elevation: 0,
                surfaceTintColor: Colors.transparent,
                leading: IconButton(
                  onPressed: () {
                    Navigator.pop(
                      context,
                      _hasChanges ? currentCustomer : null,
                    );
                  },
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: isDark ? Colors.white : ColorManager.black,
                  ),
                ),
                title: Text(
                  l10n.payInstallment,
                  style: TextStyle(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : ColorManager.black,
                  ),
                ),
              ),
              bottomNavigationBar: InstallmentPayBottomBar(
                customer: currentCustomer,
                selectedIndex: _selectedIndex,
                primaryColor: primaryColor,
                isDark: isDark,
                currency: currency,
                onPaymentConfirmed: (paymentDate, paidAmount) {
                  _paymentCubit.confirmPayment(
                    selectedIndex: _selectedIndex,
                    paymentDate: paymentDate,
                    paidAmount: paidAmount,
                  );
                },
                onArchivePressed: () {
                  _confirmArchiveCustomer(currentCustomer);
                },
                onPdfPressed: () {
                  _generateCustomerPdf(currentCustomer);
                },
              ),
              body: SafeArea(
                child: SingleChildScrollView(
                  padding: REdgeInsets.fromLTRB(14, 8, 14, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InstallmentPayHeader(
                        customer: currentCustomer,
                        primaryColor: primaryColor,
                        isDark: isDark,
                      ),
                      SizedBox(height: 12.h),
                      InstallmentPaySummary(
                        customer: currentCustomer,
                        primaryColor: primaryColor,
                        isDark: isDark,
                        currency: currency,
                      ),
                      SizedBox(height: 12.h),
                      InstallmentPayProgress(
                        customer: currentCustomer,
                        primaryColor: primaryColor,
                        isDark: isDark,
                        currency: currency,
                      ),
                      SizedBox(height: 16.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            l10n.transactionHistory,
                            style: TextStyle(
                              fontSize: 15.sp,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                          Text(
                            l10n.installmentsCount(
                              currentCustomer.schedule.length,
                            ),
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: isDark
                                  ? ColorManager.darkSlateText
                                  : ColorManager.greySecondaryText,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 10.h),
                      InstallmentScheduleList(
                        customer: currentCustomer,
                        selectedIndex: _selectedIndex,
                        primaryColor: primaryColor,
                        isDark: isDark,
                        currency: currency,
                        onEditPayment: _showEditPaymentDialog,
                        onItemSelected: (index) {
                          setState(() {
                            _selectedIndex = index;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
