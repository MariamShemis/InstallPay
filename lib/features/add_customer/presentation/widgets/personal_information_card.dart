import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/core/widgets/person_image_picker.dart';
import 'package:smart_installment_management/features/add_customer/presentation/widgets/custom_dropdown_field.dart';
import 'package:smart_installment_management/features/add_customer/presentation/widgets/customer_add_text_form_field.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class PersonalInformationCard extends StatelessWidget {
  final String? selectedGroupId;
  final List<MapEntry<String, String>> groupsList;
  final ValueChanged<String?> onGroupChanged;

  final File? selectedImage;
  final String existingImagePath;
  final ValueChanged<File?> onImageChanged;

  final TextEditingController nameController;
  final TextEditingController phoneNumber1Controller;
  final TextEditingController phoneNumber2Controller;
  final TextEditingController addressController;

  const PersonalInformationCard({
    super.key,
    required this.selectedGroupId,
    required this.groupsList,
    required this.onGroupChanged,
    required this.selectedImage,
    this.existingImagePath = '',
    required this.onImageChanged,
    required this.nameController,
    required this.phoneNumber1Controller,
    required this.phoneNumber2Controller,
    required this.addressController,
  });

  @override
  Widget build(BuildContext context) {
    final appLocalizations = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final uniqueGroups = <MapEntry<String, String>>[];
    final usedGroupIds = <String>{};

    for (final group in groupsList) {
      final groupId = group.key.trim();

      if (groupId.isEmpty || usedGroupIds.contains(groupId)) {
        continue;
      }

      usedGroupIds.add(groupId);
      uniqueGroups.add(group);
    }

    final safeGroupId =
        uniqueGroups.any((group) => group.key == selectedGroupId)
        ? selectedGroupId
        : null;

    final existingImageProvider = selectedImage == null
        ? LocalImageService.getImageProvider(existingImagePath)
        : null;

    return Card(
      child: Padding(
        padding: REdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.person_outline_rounded,
                  color: isDark
                      ? ColorManager.darkAccentGreen
                      : ColorManager.primaryColor,
                  size: 22.r,
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    appLocalizations.personalInformation,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 20.h),
            Center(
              child: PersonImagePicker(
                imageUrl: existingImagePath,
                onImageChanged: onImageChanged,
                radius: 48,
              ),
            ),
            SizedBox(height: 20.h),
            CustomDropdownField<String>(
              labelText: appLocalizations.group,
              hintText: appLocalizations.selectGroup,
              value: safeGroupId,
              prefixIcon: const Icon(Icons.group_outlined),
              items: uniqueGroups.map((group) {
                return DropdownMenuItem<String>(
                  value: group.key,
                  child: Text(group.value, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: onGroupChanged,
            ),
            SizedBox(height: 14.h),
            CustomersAddTextFormField(
              labelText: appLocalizations.customerName,
              hintText: appLocalizations.enter_customer_name,
              controller: nameController,
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
            SizedBox(height: 14.h),
            CustomersAddTextFormField(
              labelText: '${appLocalizations.phoneNumber} 1',
              hintText: appLocalizations.enter_phone_number,
              controller: phoneNumber1Controller,
              keyboardType: TextInputType.phone,
              isRequired: false,
              prefixIcon: const Icon(Icons.phone_outlined),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s]')),
              ],
            ),
            SizedBox(height: 14.h),
            CustomersAddTextFormField(
              labelText: '${appLocalizations.phoneNumber} 2',
              hintText: appLocalizations.enter_phone_number,
              controller: phoneNumber2Controller,
              keyboardType: TextInputType.phone,
              isRequired: false,
              prefixIcon: const Icon(Icons.phone_android_outlined),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s]')),
              ],
            ),
            SizedBox(height: 14.h),
            CustomersAddTextFormField(
              labelText: appLocalizations.address,
              hintText: appLocalizations.enter_customer_address,
              controller: addressController,
              multiLine: true,
              isRequired: false,
              prefixIcon: const Icon(Icons.location_on_outlined),
            ),
          ],
        ),
      ),
    );
  }
}
