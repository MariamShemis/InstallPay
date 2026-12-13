import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';

class MonthDialog extends StatefulWidget {
  final String initialValue;
  final String initialStartMonth;
  final String initialPercentage;
  final bool isArabic;
  final Color textColor;
  final Color accentColor;
  final Color secondaryTextColor;
  final ValueChanged<String> onConfirm;

  const MonthDialog({
    super.key,
    required this.initialValue,
    required this.initialStartMonth,
    required this.initialPercentage,
    required this.isArabic,
    required this.textColor,
    required this.accentColor,
    required this.secondaryTextColor,
    required this.onConfirm,
  });

  @override
  State<MonthDialog> createState() => MonthDialogState();
}

class MonthDialogState extends State<MonthDialog> {
  late final TextEditingController monthController;
  late final TextEditingController startMonthController;
  late final TextEditingController percentageController;

  @override
  void initState() {
    super.initState();

    monthController = TextEditingController(text: widget.initialValue);

    startMonthController = TextEditingController(
      text: widget.initialStartMonth,
    );

    percentageController = TextEditingController(
      text: widget.initialPercentage,
    );

    startMonthController.addListener(_updatePercentage);
  }

  void _updatePercentage() {
    final startMonth = int.tryParse(startMonthController.text.trim());

    if (startMonth == null || startMonth < 2) return;

    final percentage = 18.0 * (startMonth / 6);

    percentageController.text = percentage.toStringAsFixed(1);
  }

  @override
  void dispose() {
    startMonthController.removeListener(_updatePercentage);

    monthController.dispose();
    startMonthController.dispose();
    percentageController.dispose();

    super.dispose();
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: widget.accentColor),
      filled: true,
      fillColor: Theme.of(context).brightness == Brightness.dark
          ? ColorManager.darkSurface
          : ColorManager.white,
      labelStyle: TextStyle(color: widget.secondaryTextColor, fontSize: 13.sp),
      contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 16.h),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13.r),
        borderSide: BorderSide(
          color: widget.secondaryTextColor.withOpacity(0.3),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13.r),
        borderSide: BorderSide(color: widget.accentColor, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.isArabic ? 'إعدادات التقسيط' : 'Installment Settings',
        style: TextStyle(
          color: widget.textColor,
          fontSize: 18.sp,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: 10.h,),
          TextField(
            controller: startMonthController,
            autofocus: true,
            keyboardType: TextInputType.number,
            style: TextStyle(color: widget.textColor, fontSize: 14.sp),
            decoration: _inputDecoration(
              widget.isArabic
                  ? 'يبدأ التقسيط من شهر'
                  : 'Start installments from month',
              Icons.play_circle_outline_rounded,
            ),
          ),
          SizedBox(height: 14.h),
          TextField(
            controller: percentageController,
            readOnly: true,
            style: TextStyle(
              color: widget.accentColor,
              fontSize: 14.sp,
              fontWeight: FontWeight.bold,
            ),
            decoration: _inputDecoration(
              widget.isArabic ? 'نسبة الزيادة الأساسية %' : 'Base Increase %',
              Icons.percent_rounded,
            ),
          ),
          SizedBox(height: 14.h),
          TextField(
            controller: monthController,
            keyboardType: TextInputType.number,
            style: TextStyle(color: widget.textColor, fontSize: 14.sp),
            decoration: _inputDecoration(
              widget.isArabic
                  ? 'ينتهي التقسيط عند شهر'
                  : 'Installments end at month',
              Icons.date_range_rounded,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            widget.isArabic ? 'إلغاء' : 'Cancel',
            style: const TextStyle(color: ColorManager.red),
          ),
        ),
        TextButton(
          onPressed: () {
            final startMonth = int.tryParse(startMonthController.text.trim());

            final months = int.tryParse(monthController.text.trim());

            final percentage = double.tryParse(
              percentageController.text.trim(),
            );

            if (startMonth == null ||
                startMonth < 2 ||
                months == null ||
                months < startMonth ||
                percentage == null) {
              return;
            }
            widget.onConfirm('$startMonth|$percentage|$months');
            Navigator.pop(context);
          },
          child: Text(
            widget.isArabic ? 'تأكيد' : 'Confirm',
            style: const TextStyle(color: ColorManager.green),
          ),
        ),
      ],
    );
  }
}
