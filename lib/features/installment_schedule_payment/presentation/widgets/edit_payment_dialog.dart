import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/utils/helper/saturday_calendar_localizations.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class EditPaymentDialog extends StatefulWidget {
  final double initialAmount;
  final DateTime initialDate;
  final AppLocalizations l10n;
  final bool isDark;
  final Color primaryColor;
  final Color cardColor;
  final Color boxColor;
  final Color textColor;
  final Color secondaryColor;
  final Color borderColor;

  const EditPaymentDialog({
    super.key,
    required this.initialAmount,
    required this.initialDate,
    required this.l10n,
    required this.isDark,
    required this.primaryColor,
    required this.cardColor,
    required this.boxColor,
    required this.textColor,
    required this.secondaryColor,
    required this.borderColor,
  });

  @override
  State<EditPaymentDialog> createState() => _EditPaymentDialogState();
}

class _EditPaymentDialogState extends State<EditPaymentDialog> {
  late final TextEditingController _controller;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialAmount.toStringAsFixed(2),
    );
    _selectedDate = widget.initialDate;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = DateFormat(
      'dd MMM yyyy',
      Localizations.localeOf(context).toString(),
    ).format(_selectedDate);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: 20.w),
      child: Container(
        padding: REdgeInsets.all(20),
        decoration: BoxDecoration(
          color: widget.cardColor,
          borderRadius: BorderRadius.circular(24.r),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.edit_note_rounded,
                    size: 27.r,
                    color: widget.primaryColor,
                  ),
                  SizedBox(width: 14.w),
                  Text(
                    widget.l10n.edit,
                    style: TextStyle(
                      fontSize: 18.sp,
                      fontWeight: FontWeight.bold,
                      color: widget.textColor,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 22.h),
              Text(
                widget.l10n.paid_Amount,
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: widget.secondaryColor,
                ),
              ),
              SizedBox(height: 8.h),
              Container(
                decoration: BoxDecoration(
                  color: widget.boxColor,
                  borderRadius: BorderRadius.circular(14.r),
                  border: Border.all(color: widget.borderColor),
                ),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.bold,
                    color: widget.textColor,
                  ),
                  decoration: InputDecoration(
                    prefixIcon: Icon(
                      Icons.payments_outlined,
                      color: widget.primaryColor,
                    ),
                    border: InputBorder.none,
                    contentPadding: REdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 15,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 18.h),
              Text(
                widget.l10n.paymentDate,
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: widget.secondaryColor,
                ),
              ),
              SizedBox(height: 8.h),
              InkWell(
                borderRadius: BorderRadius.circular(14.r),
                onTap: () async {
                  final pickedDate = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(1980, 1, 1),
                    lastDate: DateTime(2100, 12, 31),
                    locale: Localizations.localeOf(context),

                    builder: (pickerContext, child) {
                      return Localizations.override(
                        context: pickerContext,
                        delegates: const [
                          SaturdayMaterialLocalizationsDelegate(),
                        ],
                        child: Theme(
                          data: widget.isDark
                              ? ThemeData.dark().copyWith(
                                  colorScheme: ColorScheme.dark(
                                    primary: ColorManager.darkAccentGreen,
                                    onPrimary: ColorManager.white,
                                    surface: ColorManager.darkSurface,
                                    onSurface: ColorManager.white,
                                  ),
                                )
                              : ThemeData.light().copyWith(
                                  colorScheme: const ColorScheme.light(
                                    primary: ColorManager.primaryColor,
                                    onPrimary: ColorManager.white,
                                    surface: ColorManager.white,
                                    onSurface: ColorManager.black,
                                  ),
                                ),
                          child: child!,
                        ),
                      );
                    },
                  );
                  if (pickedDate != null && mounted) {
                    setState(() {
                      _selectedDate = pickedDate;
                    });
                  }
                },
                child: Container(
                  padding: REdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: widget.boxColor,
                    borderRadius: BorderRadius.circular(14.r),
                    border: Border.all(
                      color: widget.primaryColor,
                      width: 1.2.w,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 17.r,
                        color: widget.primaryColor,
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: Text(
                          formattedDate,
                          style: TextStyle(
                            fontSize: 13.sp,
                            fontWeight: FontWeight.bold,
                            color: widget.primaryColor,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.edit_calendar_outlined,
                        size: 19.r,
                        color: widget.primaryColor,
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 24.h),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: widget.secondaryColor,
                        side: BorderSide(color: widget.borderColor),
                        padding: REdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      child: Text(
                        widget.l10n.cancel,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        final amount = double.tryParse(_controller.text.trim());
                        if (amount == null || !amount.isFinite || amount < 0) {
                          return;
                        }
                        Navigator.pop(context, (amount, _selectedDate));
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: widget.primaryColor,
                        foregroundColor: ColorManager.white,
                        elevation: 0,
                        padding: REdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      child: Text(
                        widget.l10n.save,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
