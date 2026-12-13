import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/routes/app_routes.dart';
import 'package:smart_installment_management/core/utils/extensions/extensions.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/core/widgets/custom_search_text_field.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/cubit/customers_cubit.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/cubit/customers_state.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/presentation/widgets/archive_customers_page.dart';
import 'package:smart_installment_management/features/main_layout/customers/presentation/widgets/calculator_dialog.dart';
import 'package:smart_installment_management/features/main_layout/customers/presentation/widgets/custom_filter_search.dart';
import 'package:smart_installment_management/features/main_layout/customers/presentation/widgets/customer_card.dart';
import 'package:smart_installment_management/features/main_layout/customers/presentation/widgets/customers_empty_state.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class CustomersTab extends StatefulWidget {
  const CustomersTab({super.key});

  @override
  State<CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends State<CustomersTab> {
  late final CustomersCubit _customersCubit;
  late final TextEditingController _searchController;
  late final ScrollController _customersScrollController;

  List<String> getFilter(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    return [l10n.all, l10n.paid, l10n.unpaid, l10n.due, l10n.overdue];
  }

  @override
  void initState() {
    super.initState();
    _customersCubit = CustomersCubit();
    _searchController = TextEditingController();
    _customersScrollController = ScrollController();
    _customersScrollController.addListener(_onCustomersScroll);
  }

  @override
  void dispose() {
    _customersScrollController.removeListener(_onCustomersScroll);
    _searchController.dispose();
    _customersScrollController.dispose();
    _customersCubit.close();
    super.dispose();
  }

  void _onCustomersScroll() {
    if (!_customersScrollController.hasClients) return;

    final position = _customersScrollController.position;

    if (position.pixels >= position.maxScrollExtent - 300) {
      _customersCubit.loadMoreCustomers();
    }
  }

  Future<void> _showCustomersFilter(
    BuildContext context,
    CustomersState state,
  ) async {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    final cubit = context.read<CustomersCubit>();

    String selectedGroupId = state.selectedGroupId;
    int selectedStatusIndex = state.selectedFilterIndex;
    final groups = state.groups;

    if (selectedStatusIndex >= getFilter(context).length) {
      selectedStatusIndex = 0;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final theme = Theme.of(context);

            return CustomFilterSearch(
              isCustomer: true,
              valueDropDownGroups:
                  [
                    '__all__',
                    '__other__',
                    ...groups.map((group) => group.id),
                  ].contains(selectedGroupId)
                  ? selectedGroupId
                  : '__all__',
              itemsGroups: [
                DropdownMenuItem(value: '__all__', child: Text(l10n.allGroups)),
                DropdownMenuItem(value: '__other__', child: Text(l10n.other)),
                ...groups.map(
                  (group) => DropdownMenuItem<String>(
                    value: group.id,
                    child: Text(
                      group.groupTitle,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChangedGroups: (value) {
                if (value == null) return;
                setSheetState(() {
                  selectedGroupId = value;
                });
              },
              valueDropDownStatus: selectedStatusIndex,
              itemsStatus: [
                for (int i = 0; i < getFilter(context).length; i++)
                  DropdownMenuItem<int>(
                    value: i,
                    child: Text(getFilter(context)[i]),
                  ),
              ],
              onChangedStatus: (value) {
                if (value == null) return;
                setSheetState(() {
                  selectedStatusIndex = value;
                });
              },
              onPressedReset: () {
                setSheetState(() {
                  selectedGroupId = '__all__';
                  selectedStatusIndex = 0;
                });
              },
              onPressedApply: () {
                cubit.changeGroupFilter(selectedGroupId);
                cubit.changeFilter(selectedStatusIndex);
                Navigator.pop(sheetContext);
              },
              theme: theme,
            );
          },
        );
      },
    );
  }

  Future<void> _showArchiveConfirmation(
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
          title: Text(isArabic ? 'أرشفة العميل' : 'Archive Customer'),
          content: Text(
            isArabic
                ? 'هل تريد أرشفة ${customer.customerName}؟ يمكنك استعادته لاحقًا من الأرشيف.'
                : 'Do you want to archive ${customer.customerName}? You can restore the customer later.',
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
                isArabic ? 'أرشفة' : 'Archive',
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

    try {
      UiUtils.showLoading(context);
      await _customersCubit.archiveCustomer(customer);

      if (!mounted) return;

      UiUtils.hideLoading(context);

      UiUtils.showToast(
        isArabic ? 'تمت أرشفة العميل بنجاح' : 'Customer archived successfully',
        backgroundColor: Colors.green,
      );
    } catch (error) {
      if (!mounted) return;

      UiUtils.hideLoading(context);

      UiUtils.showError(
        context,
        isArabic ? 'تعذرت أرشفة العميل' : 'Could not archive customer',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<CustomersCubit>.value(
      value: _customersCubit,
      child: BlocBuilder<CustomersCubit, CustomersState>(
        builder: (context, state) {
          final appLocalizations = AppLocalizations.of(context)!;
          final theme = Theme.of(context);
          final currency = context.currencySymbol;
          final isArabic = Directionality.of(context) == TextDirection.rtl;

          final scrollbarColor = theme.brightness == Brightness.dark
              ? ColorManager.darkAccentGreen
              : ColorManager.primaryColor;

          return Scaffold(
            floatingActionButton: FloatingActionButton(
              onPressed: () async {
                await Navigator.pushNamed(context, AppRoutes.addNewCustomer);

                if (!mounted) return;

                await _customersCubit.refreshFromLocal();
              },
              child: Icon(Icons.add, color: ColorManager.white, size: 28.r),
            ),
            body: SafeArea(
              child: Padding(
                padding: REdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: 12.h),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          appLocalizations.customers,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 20.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              tooltip: isArabic
                                  ? 'أرشيف العملاء'
                                  : 'Archived Customers',
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ArchiveCustomersPage(
                                      customersCubit: _customersCubit,
                                    ),
                                  ),
                                );
                              },
                              icon: Icon(
                                Icons.archive_outlined,
                                size: 25.r,
                                color: theme.brightness == Brightness.dark
                                    ? ColorManager.darkAccentGreen
                                    : ColorManager.primaryColor,
                              ),
                            ),
                            IconButton(
                              onPressed: () {
                                CalculatorDialog.show(context);
                              },
                              icon: Icon(
                                Icons.calculate_outlined,
                                size: 26.r,
                                color: theme.brightness == Brightness.dark
                                    ? ColorManager.darkAccentGreen
                                    : ColorManager.primaryColor,
                              ),
                              tooltip: 'Calculator',
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (state.isLoading && state.allCustomers.isEmpty)
                      const Expanded(
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (state.errorMessage.isNotEmpty &&
                        state.allCustomers.isEmpty)
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding: REdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.cloud_off_outlined, size: 48),
                                SizedBox(height: 12.h),
                                Text(
                                  state.errorMessage,
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: 12.h),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    context
                                        .read<CustomersCubit>()
                                        .loadCustomers();
                                  },
                                  icon: const Icon(Icons.refresh),
                                  label: Text(appLocalizations.retry),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else if (state.allCustomers.isEmpty)
                      const Expanded(child: CustomersEmptyState())
                    else ...[
                      SizedBox(height: 8.h),
                      Row(
                        children: [
                          Expanded(
                            child: CustomSearchTextField(
                              controller: _searchController,
                              hintText:
                                  '${appLocalizations.search_customers_phone_group}...',
                              onChanged: (value) {
                                context.read<CustomersCubit>().searchCustomers(
                                  value,
                                );
                              },
                            ),
                          ),
                          SizedBox(width: 8.w),
                          Container(
                            decoration: BoxDecoration(
                              color: theme.brightness == Brightness.dark
                                  ? ColorManager.darkSurfaceVariant
                                  : ColorManager.white,
                              borderRadius: BorderRadius.circular(12.r),
                              border: Border.all(
                                color: theme.brightness == Brightness.dark
                                    ? ColorManager.darkAccentGreen1
                                    : ColorManager.primaryColor,
                              ),
                            ),
                            child: IconButton(
                              tooltip: 'Filter Customers',
                              onPressed: () =>
                                  _showCustomersFilter(context, state),
                              icon: Icon(
                                Icons.tune_rounded,
                                color: theme.brightness == Brightness.dark
                                    ? ColorManager.darkAccentGreen1
                                    : ColorManager.primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 16.h),
                      Expanded(
                        child: state.customers.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: REdgeInsets.all(20),
                                  child: Text(
                                    appLocalizations
                                        .no_customers_match_your_search_or_filter,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                              )
                            : ScrollbarTheme(
                                data: ScrollbarThemeData(
                                  thumbColor: WidgetStatePropertyAll(
                                    scrollbarColor,
                                  ),
                                  thickness: WidgetStatePropertyAll(5.w),
                                  radius: Radius.circular(8.r),
                                  minThumbLength: 36.h,
                                ),
                                child: Scrollbar(
                                  controller: _customersScrollController,
                                  thumbVisibility: true,
                                  trackVisibility: true,
                                  interactive: true,
                                  // scrollbarOrientation: isArabic
                                  //     ? ScrollbarOrientation.left
                                  //     : ScrollbarOrientation.right,
                                  scrollbarOrientation: ScrollbarOrientation.right,
                                  child: ListView.separated(
                                    controller: _customersScrollController,
                                    padding: REdgeInsets.only(
                                      bottom: 20,
                                      left: 0,
                                      right: 11,
                                    ),
                                    itemCount:
                                        state.customers.length +
                                        (state.isLoadingMore ? 1 : 0),
                                    separatorBuilder: (context, index) {
                                      return SizedBox(height: 12.h);
                                    },
                                    itemBuilder: (context, index) {
                                      if (index >= state.customers.length) {
                                        return Padding(
                                          padding: REdgeInsets.symmetric(
                                            vertical: 16,
                                          ),
                                          child: const Center(
                                            child: CircularProgressIndicator(),
                                          ),
                                        );
                                      }

                                      final customer = state.customers[index];

                                      return CustomerCard(
                                        customer: customer,
                                        currency: currency,
                                        onViewDetails: () async {
                                          final changed =
                                              await Navigator.pushNamed<bool>(
                                                context,
                                                AppRoutes.customerDetails,
                                                arguments: customer,
                                              );
                                          if (!mounted || changed != true)
                                            return;
                                          await _customersCubit
                                              .refreshFromLocal();
                                        },
                                        onPayInstallment: () async {
                                          final updatedCustomer =
                                              await Navigator.pushNamed<
                                                CustomerModel?
                                              >(
                                                context,
                                                AppRoutes.payInstallment,
                                                arguments: customer,
                                              );

                                          if (!mounted ||
                                              updatedCustomer == null)
                                            return;

                                          await _customersCubit
                                              .refreshFromLocal();

                                          if (!mounted) return;

                                          if (_customersScrollController
                                              .hasClients) {
                                            _customersScrollController.jumpTo(
                                              0,
                                            );
                                          }
                                        },
                                        onArchive: () {
                                          _showArchiveConfirmation(
                                            context,
                                            customer,
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
