import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/features/add_customer/presentation/view/add_customer_screen.dart';
import 'package:smart_installment_management/features/cash_to_monthly_parts/data/cubit/cash_to_monthly_parts_cubit.dart';
import 'package:smart_installment_management/features/cash_to_monthly_parts/data/cubit/cash_to_monthly_parts_state.dart';
import 'package:smart_installment_management/features/cash_to_monthly_parts/data/model/cash_installment_row.dart';
import 'package:smart_installment_management/features/cash_to_monthly_parts/presentation/widgets/month_dialog.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

import '../../../../core/costants/color_manager.dart';

class CashToMonthlyParts extends StatefulWidget {
  const CashToMonthlyParts({super.key});

  @override
  State<CashToMonthlyParts> createState() => _CashToMonthlyPartsState();
}

class _CashToMonthlyPartsState extends State<CashToMonthlyParts> {
  final cashController = TextEditingController();
  final downController = TextEditingController(text: '0');
  final nameProductController = TextEditingController();
  final descriptionController = TextEditingController();

  final monthController = TextEditingController(text: '18');
  final startMonthController = TextEditingController(text: '6');
  final percentageController = TextEditingController(text: '18');
  bool _showRate = false;

  bool get isArabic => Localizations.localeOf(context).languageCode == 'ar';

  bool get isDark => Theme.of(context).brightness == Brightness.dark;

  Color get textColor => isDark ? ColorManager.white : ColorManager.navyText;

  Color get secondaryTextColor =>
      isDark ? ColorManager.darkMutedText : ColorManager.greyText;

  Color get cardColor => isDark ? ColorManager.darkSurface : ColorManager.white;

  Color get borderColor =>
      isDark ? ColorManager.darkSurfaceVariant : ColorManager.blueLightTint;

  Color get accentColor =>
      isDark ? ColorManager.darkAccentGreen : ColorManager.primaryColor;

  String get pageTitle => isArabic ? 'حاسبة التقسيط' : 'Installment Calculator';

  String get cashLabel => isArabic ? 'سعر الشراء' : 'Purchase Price';

  String get downLabel => isArabic ? 'المقدم' : 'Down Payment';

  String get descriptionLabel => isArabic ? 'الوصف' : 'Description';

  String get netAmountLabel => isArabic ? 'صافي المبلغ' : 'Net Amount';

  String get monthsColumn => isArabic ? 'الشهور' : 'Months';

  String get installmentColumn => isArabic ? 'القسط' : 'Installment';

  String get totalColumn => isArabic ? 'الإجمالي' : 'Total';

  String get percentageColumn => isArabic ? 'النسبة' : 'Rate';
  CashInstallmentRow? _selectedInstallment;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      calculateTable();
    });
  }

  double _readNumber(TextEditingController controller) {
    return double.tryParse(controller.text.trim()) ?? 0;
  }

  void calculateTable() {
    _selectedInstallment = null;

    context.read<CashToMonthlyPartsCubit>().calculate(
      cash: _readNumber(cashController),
      downPayment: _readNumber(downController),
      months: int.tryParse(monthController.text.trim()) ?? 0,
      startMonth: int.tryParse(startMonthController.text.trim()) ?? 6,
      basePercentage: _readNumber(percentageController),
    );
  }

  void showMonthDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return MonthDialog(
          initialValue: monthController.text,
          initialStartMonth: startMonthController.text,
          initialPercentage: percentageController.text,
          isArabic: isArabic,
          textColor: textColor,
          accentColor: accentColor,
          secondaryTextColor: secondaryTextColor,
          onConfirm: (value) {
            final values = value.split('|');

            if (values.length != 3) return;

            startMonthController.text = values[0];
            percentageController.text = values[1];
            monthController.text = values[2];

            calculateTable();
          },
        );
      },
    );
  }

  @override
  void dispose() {
    cashController.dispose();
    downController.dispose();
    nameProductController.dispose();
    descriptionController.dispose();
    monthController.dispose();
    percentageController.dispose();
    startMonthController.dispose();
    super.dispose();
  }

  Future<void> _showSaveCustomerDialog() async {
    final cash = _readNumber(cashController);
    final downPayment = _readNumber(downController);

    if (cash <= 0) {
      UiUtils.showError(
        context,
        isArabic
            ? 'من فضلك أدخلي سعر الشراء أولاً'
            : 'Please enter the purchase price first',
      );
      return;
    }

    if (downPayment < 0 || downPayment > cash) {
      UiUtils.showError(
        context,
        isArabic
            ? 'المقدم لا يمكن أن يكون أكبر من سعر الشراء'
            : 'Down payment cannot exceed the purchase price',
      );
      return;
    }
    final selectedRow = _selectedInstallment;

    if (selectedRow == null) {
      UiUtils.showError(
        context,
        isArabic
            ? 'اختاري مدة التقسيط من الجدول أولاً'
            : 'Please select an installment row first',
      );
      return;
    }

    final shouldContinue = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isArabic ? 'إضافة عميل' : 'Add Customer'),
          content: Text(
            isArabic
                ? 'هل تريدين إضافة البيانات إلى صفحة عميل جديد؟'
                : 'Do you want to transfer these details to a new customer?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(
                isArabic ? 'إلغاء' : 'Cancel',
                style: TextStyle(color: ColorManager.red),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(isArabic ? 'متابعة' : 'Continue'),
            ),
          ],
        );
      },
    );

    if (shouldContinue != true || !mounted) return;

    final draftCustomer = CustomerModel(
      customerName: '',
      customerPhone: '',
      phoneNumber1: '',
      phoneNumber2: '',
      address: '',
      groupId: '__other__',
      groupName: 'Other',
      contractDate: DateTime.now().toString().split(' ')[0],
      contractName: nameProductController.text.trim(),
      purchasePrice: cash,
      sellingPrice: selectedRow.totalPrice,
      downPayment: downPayment,
      debtAmount: selectedRow.totalPrice - downPayment,
      installmentAmount: selectedRow.monthly,
      installmentType: 'Monthly',
      installmentsCount: 0,
      firstInstallmentDate: '',
      paidValue: 0,
      status: 'Up to Date',
      nextDueDate: '',
      description: descriptionController.text.trim(),
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddCustomerScreen(customer: draftCustomer),
      ),
    );
  }

  Widget _buildInput({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    void Function(String)? onChanged,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textAlign: TextAlign.start,
      onChanged: onChanged,
      maxLines: maxLines,
      minLines: 1,
      style: TextStyle(
        color: textColor,
        fontSize: 14.sp,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: accentColor, size: 20.r),
        filled: true,
        fillColor: cardColor,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 14.w,
          vertical: 16.h,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.auto,
        labelStyle: TextStyle(
          color: secondaryTextColor,
          fontSize: 12.sp,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13.r),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13.r),
          borderSide: BorderSide(color: accentColor, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildNetAmount() {
    final cash = _readNumber(cashController);
    final down = _readNumber(downController);
    final remaining = cash - down;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 5.h),
      decoration: BoxDecoration(
        color: isDark
            ? ColorManager.darkGreenContainer
            : ColorManager.greenOpacity10,
        borderRadius: BorderRadius.circular(13.r),
        border: Border.all(
          color: isDark
              ? ColorManager.darkGreenOpacity40
              : ColorManager.greenOpacity20,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon(
          //   Icons.account_balance_wallet_rounded,
          //   color: accentColor,
          //   size: 22.r,
          // ),
          // SizedBox(width: 8.w),
          Row(
            children: [
              Expanded(
                child: Text(
                  netAmountLabel,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Text(
            remaining.toStringAsFixed(0),
            style: TextStyle(
              color: accentColor,
              fontSize: 17.sp,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTable(CashCalculationState state) {
    if (state.rows.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(30.r),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.calculate_outlined,
                size: 45.r,
                color: secondaryTextColor,
              ),
              SizedBox(height: 10.h),
              Text(
                isArabic
                    ? 'أدخلي سعر الشراء لعرض جدول الأقساط'
                    : 'Enter the purchase price to show installments',
                textAlign: TextAlign.center,
                style: TextStyle(color: secondaryTextColor, fontSize: 13.sp),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: MediaQuery.of(context).size.width - 32.w,
        ),
        child: Center(
          child: DataTable(
            horizontalMargin: 12.w,
            columnSpacing: 24.w,
            headingRowHeight: 35.h,
            dataRowMinHeight: 35.h,
            dataRowMaxHeight: 42.h,
            headingRowColor: WidgetStatePropertyAll(
              isDark
                  ? ColorManager.darkSurfaceVariant
                  : ColorManager.blueSoftBackground,
            ),
            columns: [
              DataColumn(
                label: Center(
                  child: _tableHeading(isArabic ? 'اختيار' : 'Select'),
                ),
              ),
              DataColumn(label: Center(child: _tableHeading(monthsColumn))),
              if (_showRate)
                DataColumn(
                  label: Center(child: _tableHeading(percentageColumn)),
                ),
              DataColumn(
                label: Center(child: _tableHeading(installmentColumn)),
              ),
              DataColumn(label: Center(child: _tableHeading(totalColumn))),
            ],
            rows: state.rows.map((row) {
              final isSelected = _selectedInstallment?.month == row.month;

              return DataRow(
                cells: [
                  DataCell(
                    Center(
                      child: Checkbox(
                        value: isSelected,
                        activeColor: accentColor,
                        onChanged: (value) {
                          setState(() {
                            _selectedInstallment = value == true ? row : null;
                          });
                        },
                      ),
                    ),
                  ),
                  DataCell(Center(child: _tableValue(row.month.toString()))),
                  if (_showRate)
                    DataCell(
                      Center(
                        child: _tableValue(
                          '${row.increasePercentage.toStringAsFixed(1)}%',
                          color: accentColor,
                        ),
                      ),
                    ),
                  DataCell(
                    Center(
                      child: _tableValue(
                        row.monthly.toStringAsFixed(0),
                        color: accentColor,
                      ),
                    ),
                  ),
                  DataCell(
                    Center(
                      child: _tableValue(
                        row.totalPrice.toStringAsFixed(0),
                        bold: true,
                      ),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _tableHeading(String value) {
    return Text(
      value,
      style: TextStyle(
        color: textColor,
        fontSize: 12.sp,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _tableValue(String value, {Color? color, bool bold = false}) {
    return Text(
      value,
      style: TextStyle(
        color: color ?? textColor,
        fontSize: 12.sp,
        fontWeight: bold ? FontWeight.bold : FontWeight.w600,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : ColorManager.black,
            ),
          ),
          title: Text(pageTitle),
          actions: [
            IconButton(
              onPressed: _showSaveCustomerDialog,
              icon: Icon(Icons.save_alt_outlined, color: accentColor),
            ),
            IconButton(
              onPressed: showMonthDialog,
              tooltip: isArabic ? 'إعدادات التقسيط' : 'Installment Settings',
              icon: Icon(Icons.tune_rounded, color: accentColor),
            ),
            SizedBox(width: 5.w),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.all(16.r),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    children: [
                      SizedBox(height: 6.h),
                      Row(
                        children: [
                          Expanded(
                            child: _buildInput(
                              label: cashLabel,
                              controller: cashController,
                              icon: Icons.payments_rounded,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) {
                                setState(() {});
                                calculateTable();
                              },
                            ),
                          ),
                          SizedBox(width: 10.w),
                          Expanded(child: _buildNetAmount()),
                        ],
                      ),
                      SizedBox(height: 12.h),
                      _buildInput(
                        label: downLabel,
                        controller: downController,
                        icon: Icons.price_check_rounded,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) {
                          setState(() {});
                          calculateTable();
                        },
                      ),
                      SizedBox(height: 12.h),
                      // _buildInput(
                      //   label: l10n.contractName,
                      //   controller: nameProductController,
                      //   icon: Icons.inventory_2_outlined,
                      // ),
                      // SizedBox(height: 12.h),
                      // _buildInput(
                      //   label: descriptionLabel,
                      //   controller: descriptionController,
                      //   icon: Icons.description_outlined,
                      // ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildInput(
                              label: l10n.contractName,
                              controller: nameProductController,
                              icon: Icons.inventory_2_outlined,
                              maxLines: 2,
                            ),
                          ),
                          SizedBox(width: 5.w),
                          Expanded(
                            child: _buildInput(
                              label: descriptionLabel,
                              controller: descriptionController,
                              icon: Icons.description_outlined,
                              maxLines: 2,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 18.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.table_chart_rounded,
                                color: accentColor,
                                size: 20.r,
                              ),
                              SizedBox(width: 8.w),
                              Text(
                                isArabic
                                    ? 'جدول الأقساط'
                                    : 'Installment Schedule',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            onPressed: () {
                              setState(() {
                                _showRate = !_showRate;
                              });
                            },
                            tooltip: _showRate
                                ? (isArabic ? 'إخفاء النسبة' : 'Hide Rate')
                                : (isArabic ? 'إظهار النسبة' : 'Show Rate'),
                            icon: Icon(
                              _showRate
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: accentColor,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 5.h),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(15.r),
                          border: Border.all(color: borderColor),
                        ),
                        child:
                            BlocBuilder<
                              CashToMonthlyPartsCubit,
                              CashCalculationState
                            >(
                              builder: (context, state) {
                                return _buildTable(state);
                              },
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
