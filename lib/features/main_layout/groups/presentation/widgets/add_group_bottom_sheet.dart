import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/core/widgets/person_image_picker.dart';
import 'package:smart_installment_management/features/add_customer/presentation/widgets/customer_add_text_form_field.dart';
import 'package:smart_installment_management/features/main_layout/groups/data/model/group_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class AddGroupBottomSheet extends StatefulWidget {
  final GroupModel? group;

  const AddGroupBottomSheet({super.key, this.group});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return const AddGroupBottomSheet();
      },
    );
  }

  static Future<bool?> showEdit(BuildContext context, GroupModel group) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return AddGroupBottomSheet(group: group);
      },
    );
  }

  @override
  State<AddGroupBottomSheet> createState() => _AddGroupBottomSheetState();
}

class _AddGroupBottomSheetState extends State<AddGroupBottomSheet> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _groupNameController = TextEditingController();
  final TextEditingController _collectorNameController =
      TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  File? _selectedImage;
  String? _existingImageUrl;
  String? _existingLocalImagePath;

  bool _imageRemoved = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();

    final group = widget.group;

    if (group != null) {
      _groupNameController.text = group.groupTitle;
      _collectorNameController.text = group.collectorName;
      _phoneController.text = group.collectorPhone;
      _addressController.text = group.address;
      _existingImageUrl = group.imageUrl;
      _existingLocalImagePath = group.localImagePath;
    }
  }

  @override
  void dispose() {
    _groupNameController.dispose();
    _collectorNameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _onImageChanged(File? image) {
    if (!mounted) return;

    setState(() {
      _selectedImage = image;
      _imageRemoved = image == null;
    });
  }

  Future<String?> _getImagePathForSaving() async {
    if (_selectedImage != null) {
      return await LocalImageService.saveImageLocally(_selectedImage!);
    }

    return _existingLocalImagePath;
  }

  Future<void> _saveGroup() async {
    if (_isSaving) return;

    if (!_formKey.currentState!.validate()) return;

    final groupName = _groupNameController.text.trim();
    final collectorName = _collectorNameController.text.trim();

    if (groupName.isEmpty || collectorName.isEmpty) {
      UiUtils.showError(context, AppLocalizations.of(context)!.requiredField);
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final existingGroup = widget.group;
      final localImagePath = await _getImagePathForSaving();

      if (!mounted) return;

      if (existingGroup == null) {
        final group = GroupModel(
          groupTitle: groupName,
          collectorName: collectorName,
          collectorPhone: _phoneController.text.trim(),
          address: _addressController.text.trim(),
          imageUrl: null,
          localImagePath: localImagePath,
        );

        await TaqseetFirestoreServices.saveRecord(
          type: 'group',
          data: group.toMap(),
        );
      } else {
        final updatedGroup = existingGroup.copyWith(
          groupTitle: groupName,
          collectorName: collectorName,
          collectorPhone: _phoneController.text.trim(),
          address: _addressController.text.trim(),
          imageUrl: _imageRemoved ? null : existingGroup.imageUrl,
          localImagePath: localImagePath,
          clearImage: _imageRemoved,
        );

        await TaqseetFirestoreServices.saveRecord(
          type: 'group',
          documentId: existingGroup.id,
          data: updatedGroup.toMap(),
        );
      }

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error, stackTrace) {
      debugPrint('Save group error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      UiUtils.showError(context, AppLocalizations.of(context)!.operationFailed);
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final sheetBg = isDark ? ColorManager.darkSurface : ColorManager.white;

    final primaryTextColor = isDark
        ? ColorManager.white
        : ColorManager.navyText;

    final secondaryTextColor = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        padding: REdgeInsets.all(20),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40.w,
                    height: 4.h,
                    margin: REdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: secondaryTextColor.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(2.r),
                    ),
                  ),
                ),
                Text(
                  widget.group == null ? l10n.addNewGroup : l10n.editGroup,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.bold,
                    color: primaryTextColor,
                  ),
                ),
                SizedBox(height: 20.h),

                Center(
                  child: PersonImagePicker(
                    imageUrl: _imageRemoved
                        ? null
                        : (_existingLocalImagePath ?? _existingImageUrl),
                    radius: 43,
                    onImageChanged: _onImageChanged,
                  ),
                ),

                SizedBox(height: 20.h),

                CustomersAddTextFormField(
                  labelText: l10n.groupName,
                  hintText: l10n.enter_group_name,
                  controller: _groupNameController,
                  prefixIcon: Icon(Icons.folder_outlined, size: 22.r),
                ),
                SizedBox(height: 14.h),

                CustomersAddTextFormField(
                  labelText: l10n.collectorName,
                  hintText: l10n.enter_responsible_person_name,
                  controller: _collectorNameController,
                  prefixIcon: Icon(Icons.person_outline, size: 22.r),
                ),
                SizedBox(height: 14.h),

                CustomersAddTextFormField(
                  labelText: l10n.phoneNumber,
                  hintText: l10n.enter_phone_number,
                  controller: _phoneController,
                  isRequired: false,
                  keyboardType: TextInputType.phone,
                  prefixIcon: Icon(Icons.phone_outlined, size: 22.r),
                ),
                SizedBox(height: 14.h),

                CustomersAddTextFormField(
                  labelText: l10n.address,
                  hintText: l10n.enter_address,
                  controller: _addressController,
                  isRequired: false,
                  prefixIcon: Icon(Icons.location_on_outlined, size: 22.r),
                ),
                SizedBox(height: 24.h),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _saveGroup,
                    style: ElevatedButton.styleFrom(
                      padding: REdgeInsets.symmetric(vertical: 14),
                      backgroundColor: isDark
                          ? const Color(0xFF15966D)
                          : const Color(0xFF006C4D),
                      foregroundColor: Colors.white,
                    ),
                    child: _isSaving
                        ? SizedBox(
                            width: 22.r,
                            height: 22.r,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            widget.group == null ? l10n.save : l10n.saveChanges,
                          ),
                  ),
                ),
                SizedBox(height: 20.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
