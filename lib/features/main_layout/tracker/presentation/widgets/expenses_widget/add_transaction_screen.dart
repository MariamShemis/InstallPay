import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/utils/helper/saturday_calendar_localizations.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/core/widgets/person_image_picker.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/cubit/expense/tracker_expense_cubit.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class AddTransactionScreen extends StatefulWidget {
  final IncomeExpenseModel? record;

  const AddTransactionScreen({super.key, this.record});

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _reasonController = TextEditingController();
  final _incomeController = TextEditingController();
  final _expenseController = TextEditingController();

  DateTime? _incomeDate;
  DateTime? _expenseDate;
  File? _selectedImage;
  bool _isSaving = false;

  bool get _isEditing => widget.record != null;

  @override
  void initState() {
    super.initState();

    final record = widget.record;

    if (record != null) {
      _nameController.text = record.personName;
      _phoneController.text = record.phoneNumber ?? '';
      _reasonController.text = record.reason ?? '';

      _incomeController.text = record.incomeAmount > 0
          ? record.incomeAmount.toString()
          : '';

      _expenseController.text = record.expenseAmount > 0
          ? record.expenseAmount.toString()
          : '';

      _incomeDate = record.incomeAmount > 0
          ? record.incomeDate ?? DateTime.now()
          : null;

      _expenseDate = record.expenseAmount > 0
          ? record.expenseDate ?? DateTime.now()
          : null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _reasonController.dispose();
    _incomeController.dispose();
    _expenseController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isIncome) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final primaryColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;

    final selectedDate = isIncome ? _incomeDate : _expenseDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? DateTime.now(),
      firstDate: DateTime(1980),
      lastDate: DateTime(2100),
      locale: Localizations.localeOf(context),
      builder: (context, child) {
        final theme = Theme.of(context);

        return Localizations.override(
          context: context,
          delegates: const [
            SaturdayMaterialLocalizationsDelegate(),
          ],
          child: Theme(
            data: theme.copyWith(
              colorScheme: theme.colorScheme.copyWith(
                primary: primaryColor,
                onPrimary: ColorManager.white,
              ),
              datePickerTheme: DatePickerThemeData(
                backgroundColor: isDark
                    ? ColorManager.darkSurface
                    : ColorManager.white,
                headerBackgroundColor: primaryColor,
                headerForegroundColor: ColorManager.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24.r),
                ),
              ),
            ),
            child: child!,
          ),
        );
      },
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (isIncome) {
        _incomeDate = picked;
      } else {
        _expenseDate = picked;
      }
    });
  }

  String? _validateAmount(String? value) {
    if (value == null || value.trim().isEmpty) return null;

    final amount = double.tryParse(value.trim());

    if (amount == null || amount <= 0) {
      return AppLocalizations.of(context)!.enterValidAmount;
    }

    return null;
  }

  void _onAmountChanged(String value, bool isIncome) {
    final amount = double.tryParse(value.trim());

    setState(() {
      if (isIncome) {
        if (amount != null && amount > 0) {
          _incomeDate ??= DateTime.now();
        } else {
          _incomeDate = null;
        }
      } else {
        if (amount != null && amount > 0) {
          _expenseDate ??= DateTime.now();
        } else {
          _expenseDate = null;
        }
      }
    });
  }


  Future<void> _submitData() async {
    if (!_formKey.currentState!.validate()) return;

    final l10n = AppLocalizations.of(context)!;

    final income = double.tryParse(_incomeController.text.trim()) ?? 0;
    final expense = double.tryParse(_expenseController.text.trim()) ?? 0;

    if (income <= 0 && expense <= 0) {
      UiUtils.showError(context, l10n.enterIncomeOrExpense);
      return;
    }

    setState(() => _isSaving = true);

    UiUtils.showLoading(context);

    try {
      final record = IncomeExpenseModel(
        id: widget.record?.id ?? '',
        personName: _nameController.text.trim(),
        phoneNumber: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        reason: _reasonController.text.trim().isEmpty
            ? null
            : _reasonController.text.trim(),
        incomeAmount: income,
        incomeDate: income > 0 ? _incomeDate ?? DateTime.now() : null,
        expenseDate: expense > 0 ? _expenseDate ?? DateTime.now() : null,
        expenseAmount: expense,
        imageUrl: widget.record?.imageUrl,
      );

      final cubit = context.read<TrackerExpenseCubit>();

      if (_isEditing) {
        await cubit.updateRecord(
          record: record,
          image: _selectedImage,
        );
      } else {
        await cubit.addRecord(
          record: record,
          image: _selectedImage,
        );
      }

      if (!mounted) return;

      UiUtils.hideLoading(context);
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;

      UiUtils.hideLoading(context);

      setState(() => _isSaving = false);

      UiUtils.showError(context, l10n.saveTransactionError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final primaryColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;

    final incomeColor = isDark
        ? ColorManager.darkAccentGreen1
        : ColorManager.green;

    final expenseColor = isDark ? ColorManager.redErrorDark : ColorManager.red;

    final pageColor = isDark ? ColorManager.darkSurface : ColorManager.white;

    return Scaffold(
      backgroundColor: pageColor,
      appBar: AppBar(
        backgroundColor: pageColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : ColorManager.black,
          ),
        ),
        title: Text(
          _isEditing ? l10n.editTransaction : l10n.addIncomeExpenseEntry,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: REdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Center(
                //   child: Container(
                //     width: 64.w,
                //     height: 64.w,
                //     decoration: BoxDecoration(
                //       color: isDark
                //           ? ColorManager.darkGreenOpacity30
                //           : ColorManager.greenOpacity10,
                //       borderRadius: BorderRadius.circular(18.r),
                //     ),
                //     child: Icon(
                //       Icons.swap_vert_circle_outlined,
                //       color: primaryColor,
                //       size: 34.r,
                //     ),
                //   ),
                // ),
                // SizedBox(height: 20.h),

                Center(
                  child: PersonImagePicker(
                    imageUrl: widget.record?.imageUrl,
                    onImageChanged: (image) {
                      _selectedImage = image;
                    },
                  ),
                ),
                SizedBox(height: 22.h),

                TrackerAddTextFormField(
                  controller: _nameController,
                  labelText: l10n.personName,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.enterName;
                    }
                    return null;
                  },
                ),
                SizedBox(height: 14.h),

                TrackerAddTextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  labelText: l10n.phoneNumber,
                  prefixIcon: const Icon(Icons.phone_outlined),
                ),
                SizedBox(height: 14.h),

                TrackerAddTextFormField(
                  controller: _reasonController,
                  labelText: l10n.transactionReason,
                  prefixIcon: const Icon(Icons.notes_outlined),
                  multiLine: true,
                ),
                SizedBox(height: 20.h),

                _AmountDateSection(
                  controller: _incomeController,
                  label: l10n.incomeAmount,
                  icon: Icons.north_east_rounded,
                  color: incomeColor,
                  date: _incomeDate,
                  dateLabel: l10n.incomeDate,
                  validator: _validateAmount,
                  onDateTap: () => _pickDate(true),
                  onClearDate: () {
                    setState(() => _incomeDate = null);
                  },
                  onAmountChanged: (value) {
                    _onAmountChanged(value, true);
                  },
                ),
                SizedBox(height: 18.h),

                _AmountDateSection(
                  controller: _expenseController,
                  label: l10n.expenseAmount,
                  icon: Icons.south_west_rounded,
                  color: expenseColor,
                  date: _expenseDate,
                  dateLabel: l10n.expenseDate,
                  validator: _validateAmount,
                  onDateTap: () => _pickDate(false),
                  onClearDate: () {
                    setState(() => _expenseDate = null);
                  },
                  onAmountChanged: (value) {
                    _onAmountChanged(value, false);
                  },
                ),
                SizedBox(height: 28.h),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : _submitData,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: ColorManager.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                    ),
                    icon: _isSaving
                        ? SizedBox(
                            width: 18.r,
                            height: 18.r,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(
                      _isSaving ? l10n.saving : l10n.saveTransaction,
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 30.h,)
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TrackerAddTextFormField extends StatelessWidget {
  final String labelText;
  final String? hintText;
  final String? initialValue;
  final TextEditingController? controller;
  final Widget? suffixIcon;
  final Widget? prefixIcon;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final void Function(String)? onChanged;
  final VoidCallback? onTap;
  final bool readOnly;
  final bool enabled;
  final bool multiLine;

  const TrackerAddTextFormField({
    super.key,
    required this.labelText,
    this.hintText,
    this.initialValue,
    this.controller,
    this.suffixIcon,
    this.prefixIcon,
    this.keyboardType = TextInputType.text,
    this.validator,
    this.onChanged,
    this.onTap,
    this.readOnly = false,
    this.enabled = true,
    this.multiLine = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return TextFormField(
      controller: controller,
      initialValue: initialValue,
      enabled: enabled,
      keyboardType: multiLine ? TextInputType.multiline : keyboardType,
      validator: validator,
      onChanged: onChanged,
      maxLines: multiLine ? 5 : 1,
      minLines: 1,
      onTap: onTap,
      readOnly: readOnly,
      style: theme.textTheme.bodyLarge?.copyWith(fontSize: 14.sp),
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        alignLabelWithHint: multiLine,
      ),
    );
  }
}

class _AmountDateSection extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String dateLabel;
  final IconData icon;
  final Color color;
  final DateTime? date;
  final VoidCallback onDateTap;
  final VoidCallback onClearDate;
  final String? Function(String?) validator;
  final ValueChanged<String> onAmountChanged;

  const _AmountDateSection({
    required this.controller,
    required this.label,
    required this.dateLabel,
    required this.icon,
    required this.color,
    required this.date,
    required this.onDateTap,
    required this.onClearDate,
    required this.validator,
    required this.onAmountChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final dateBackground = isDark
        ? ColorManager.darkSurfaceVariant
        : ColorManager.blueSoftBackground;

    final dateBorder = isDark
        ? ColorManager.whiteOpacity20
        : ColorManager.blueLightTint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TrackerAddTextFormField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: validator,
          labelText: label,
          prefixIcon: Icon(icon, color: color),
          onChanged: onAmountChanged,
        ),
        SizedBox(height: 9.h),
        InkWell(
          onTap: onDateTap,
          borderRadius: BorderRadius.circular(14.r),
          child: Container(
            width: double.infinity,
            padding: REdgeInsets.all(12),
            decoration: BoxDecoration(
              color: dateBackground,
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(color: dateBorder, width: 1.w),
            ),
            child: Row(
              children: [
                Container(
                  width: 40.w,
                  height: 40.w,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(11.r),
                  ),
                  child: Icon(
                    Icons.calendar_month_rounded,
                    color: color,
                    size: 20.r,
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dateLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 3.h),
                      Text(
                        date == null
                            ? AppLocalizations.of(context)!.selectDate
                            : DateFormat('dd/MM/yyyy').format(date!),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (date != null)
                  InkWell(
                    onTap: onClearDate,
                    borderRadius: BorderRadius.circular(20.r),
                    child: Padding(
                      padding: REdgeInsets.all(5),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18.r,
                        color: isDark
                            ? ColorManager.darkMutedText
                            : ColorManager.greyDark,
                      ),
                    ),
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 21.r,
                    color: isDark
                        ? ColorManager.darkMutedText
                        : ColorManager.greyDark,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
