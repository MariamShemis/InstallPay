import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/routes/app_routes.dart';
import 'package:smart_installment_management/core/utils/extensions/extensions.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/cubit/customers_cubit.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/cubit/customers_state.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/presentation/widgets/customer_card.dart';

class ArchiveCustomersPage extends StatefulWidget {
  final CustomersCubit customersCubit;
  final bool ownsCubit;

  const ArchiveCustomersPage({
    super.key,
    required this.customersCubit,
    this.ownsCubit = false,
  });

  @override
  State<ArchiveCustomersPage> createState() => _ArchiveCustomersPageState();
}

class _ArchiveCustomersPageState extends State<ArchiveCustomersPage> {
  bool _isRestoring = false;
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.customersCubit.loadAllCustomers();
      }
    });
  }
  @override
  void dispose() {
    if (widget.ownsCubit) {
      widget.customersCubit.close();
    }
    super.dispose();
  }

  Future<void> _restoreCustomer(
    BuildContext context,
    CustomerModel customer,
  ) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isArabic ? 'استعادة العميل' : 'Restore Customer'),
          content: Text(
            isArabic
                ? 'هل تريد استعادة ${customer.customerName} إلى قائمة العملاء؟'
                : 'Do you want to restore ${customer.customerName} to the customers list?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(
                isArabic ? 'إلغاء' : 'Cancel',
                style: theme.textTheme.titleSmall!.copyWith(
                  color: isDark ? ColorManager.redErrorDark : ColorManager.red,
                  fontSize: 14.sp,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                isArabic ? 'استعادة' : 'Restore',
                style: theme.textTheme.titleSmall!.copyWith(
                  color: isDark
                      ? ColorManager.darkAccentGreen
                      : ColorManager.primaryColor,
                  fontSize: 14.sp,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isRestoring = true;
    });

    try {
      await widget.customersCubit.restoreCustomer(customer);
      if (!mounted) return;
      setState(() {
        _isRestoring = false;
      });
      UiUtils.showToast(
        isArabic ? 'تمت استعادة العميل' : 'Customer restored successfully',
        backgroundColor: Colors.green,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isRestoring = false;
      });
      UiUtils.showError(
        context,
        isArabic ? 'تعذر استعادة العميل' : 'Could not restore customer',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currency = context.currencySymbol;

    return BlocProvider.value(
      value: widget.customersCubit,
      child: Scaffold(
        appBar: AppBar(
          title: Text(isArabic ? 'أرشيف العملاء' : 'Archived Customers'),
          leading: IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : ColorManager.black,
            ),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Stack(
            children: [
              BlocBuilder<CustomersCubit, CustomersState>(
                builder: (context, state) {
                  if (state.isLoading && state.archivedCustomers.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (state.archivedCustomers.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: REdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.archive_outlined,
                              size: 65.r,
                              color: isDark
                                  ? ColorManager.darkMutedText
                                  : ColorManager.greyDark,
                            ),
                            SizedBox(height: 14.h),
                            Text(
                              isArabic
                                  ? 'لا يوجد عملاء في الأرشيف'
                                  : 'No archived customers',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? ColorManager.white
                                    : ColorManager.navyText,
                              ),
                            ),
                            SizedBox(height: 6.h),
                            Text(
                              isArabic
                                  ? 'العملاء الذين تتم أرشفتهم سيظهرون هنا'
                                  : 'Archived customers will appear here',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: isDark
                                    ? ColorManager.darkMutedText
                                    : ColorManager.greyDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: REdgeInsets.all(16),
                    itemCount: state.archivedCustomers.length,
                    separatorBuilder: (_, index) => SizedBox(height: 12.h),
                    itemBuilder: (context, index) {
                      final customer = state.archivedCustomers[index];

                      return CustomerCard(
                        customer: customer,
                        currency: currency,
                        isArchivedView: true,
                        onViewDetails: () async {
                          final changed = await Navigator.pushNamed<bool>(
                            context,
                            AppRoutes.customerDetails,
                            arguments: customer,
                          );

                          if (!mounted) return;

                          if (changed == true) {
                            await widget.customersCubit.refreshFromLocal();
                            await widget.customersCubit.loadAllCustomers();
                          }
                        },
                        onRestore: () {
                          _restoreCustomer(context, customer);
                        },
                      );
                    },
                  );
                },
              ),
              if (_isRestoring)
                Container(
                  color: Colors.black.withOpacity(0.3),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: isDark
                          ? ColorManager.darkAccentGreen
                          : ColorManager.primaryColor,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
