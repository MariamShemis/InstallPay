import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/services/local_image_service.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class PersonImagePicker extends StatefulWidget {
  final String? imageUrl;
  final ValueChanged<File?> onImageChanged;
  final double radius;

  const PersonImagePicker({
    super.key,
    this.imageUrl,
    required this.onImageChanged,
    this.radius = 48,
  });

  @override
  State<PersonImagePicker> createState() => _PersonImagePickerState();
}

class _PersonImagePickerState extends State<PersonImagePicker> {
  final ImagePicker _imagePicker = ImagePicker();

  File? _selectedImage;
  String? _cachedImagePath;

  bool _isPickingImage = false;
  bool _isDownloadingImage = false;
  bool _isImageError = false;

  @override
  void initState() {
    super.initState();
    _cacheRemoteImage(widget.imageUrl);
  }

  @override
  void didUpdateWidget(covariant PersonImagePicker oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.imageUrl != widget.imageUrl) {
      _cachedImagePath = null;
      _isImageError = false;
      _cacheRemoteImage(widget.imageUrl);
    }
  }

  Future<void> _cacheRemoteImage(String? imageUrl) async {
    if (imageUrl == null || imageUrl.isEmpty) return;

    if (LocalImageService.isLocalImage(imageUrl)) {
      return;
    }

    setStateIfMounted(() {
      _isDownloadingImage = true;
    });

    try {
      final localPath = await LocalImageService.downloadAndSaveImage(imageUrl);

      if (!mounted || widget.imageUrl != imageUrl) return;

      setState(() {
        _cachedImagePath = localPath;
        _isImageError = false;
      });
    } catch (_) {
      // Keep the remote image as a fallback if downloading fails.
    } finally {
      if (mounted && widget.imageUrl == imageUrl) {
        setState(() {
          _isDownloadingImage = false;
        });
      }
    }
  }

  void setStateIfMounted(VoidCallback callback) {
    if (mounted) {
      setState(callback);
    }
  }

  Future<void> _pickImage() async {
    if (_isPickingImage) return;

    setState(() {
      _isPickingImage = true;
    });

    try {
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1200,
      );

      if (pickedFile == null || !mounted) return;

      final image = File(pickedFile.path);

      setState(() {
        _selectedImage = image;
        _isImageError = false;
      });

      widget.onImageChanged(image);
    } catch (_) {
      if (!mounted) return;

      final l10n = AppLocalizations.of(context)!;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.imageSelectionError)));
    } finally {
      if (mounted) {
        setState(() {
          _isPickingImage = false;
        });
      }
    }
  }

  void _removeImage() {
    setState(() {
      _selectedImage = null;
      _cachedImagePath = null;
      _isImageError = false;
    });

    widget.onImageChanged(null);
  }

  ImageProvider<Object>? _getImageProvider() {
    if (_selectedImage != null) {
      return FileImage(_selectedImage!);
    }

    if (_cachedImagePath != null && File(_cachedImagePath!).existsSync()) {
      return FileImage(File(_cachedImagePath!));
    }

    return LocalImageService.getImageProvider(widget.imageUrl);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isDark = theme.brightness == Brightness.dark;

    final avatarBackground = isDark
        ? ColorManager.darkSurfaceVariant
        : ColorManager.blueSoftBackground;

    final iconColor = isDark
        ? ColorManager.darkAccentGreen1
        : ColorManager.green;

    final imageProvider = _getImageProvider();
    final hasImage = imageProvider != null && !_isImageError;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              onTap: _pickImage,
              child: Container(
                width: widget.radius.r * 2,
                height: widget.radius.r * 2,
                decoration: BoxDecoration(
                  color: avatarBackground,
                  shape: BoxShape.circle,
                ),
                clipBehavior: Clip.antiAlias,
                child: hasImage
                    ? Image(
                        image: imageProvider,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        errorBuilder: (context, error, stackTrace) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted && !_isImageError) {
                              setState(() {
                                _isImageError = true;
                              });
                            }
                          });

                          return Icon(
                            Icons.person_outline_rounded,
                            size: (widget.radius * 0.9).r,
                            color: iconColor,
                          );
                        },
                      )
                    : Icon(
                        Icons.person_outline_rounded,
                        size: (widget.radius * 0.9).r,
                        color: iconColor,
                      ),
              ),
            ),

            Positioned(
              right: 0,
              bottom: 0,
              child: Material(
                color: isDark
                    ? ColorManager.darkAccentGreen
                    : ColorManager.primaryColor,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _pickImage,
                  child: Padding(
                    padding: REdgeInsets.all(7),
                    child: Icon(
                      Icons.camera_alt_outlined,
                      color: ColorManager.white,
                      size: 18.r,
                    ),
                  ),
                ),
              ),
            ),

            if (hasImage)
              Positioned(
                top: -4.h,
                right: -4.w,
                child: Material(
                  color: Colors.red,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _removeImage,
                    child: Padding(
                      padding: REdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 15.r,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),

            if (_isPickingImage || _isDownloadingImage)
              Positioned.fill(
                child: CircleAvatar(
                  radius: widget.radius.r,
                  backgroundColor: Colors.black45,
                  child: SizedBox(
                    width: 22.r,
                    height: 22.r,
                    child: const CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: 10.h),
        Text(
          hasImage ? l10n.changePhoto : l10n.addPhoto,
          style: TextStyle(
            fontSize: 12.sp,
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
