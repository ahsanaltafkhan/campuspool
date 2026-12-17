import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../services/verification_service.dart';

/// Tappable photo slot for a verification document. Images are compressed
/// (max 1600 px, JPEG q80) before upload to keep Supabase usage tiny.
class ImageSlot extends StatelessWidget {
  const ImageSlot({
    super.key,
    required this.label,
    required this.storageLabel,
    required this.value,
    required this.onChanged,
    this.cameraOnly = false,
    this.frontCamera = false,
    this.icon = Icons.add_a_photo_outlined,
    this.aspectRatio = 1.58, // ID-card ratio
  });

  final String label;
  final String storageLabel;
  final PickedImage? value;
  final ValueChanged<PickedImage> onChanged;
  final bool cameraOnly;
  final bool frontCamera;
  final IconData icon;
  final double aspectRatio;

  Future<void> _pick(BuildContext context) async {
    ImageSource? source = ImageSource.camera;
    if (!cameraOnly) {
      source = await showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_rounded),
                title: const Text('Take photo'),
                onTap: () => Navigator.pop(c, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(c, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
    }
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
        preferredCameraDevice: frontCamera ? CameraDevice.front : CameraDevice.rear,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      HapticFeedback.selectionClick();
      onChanged(PickedImage(label: storageLabel, bytes: bytes));
    } on PlatformException catch (e) {
      if (context.mounted) {
        showSnack(context, 'Camera/gallery unavailable: ${e.message ?? e.code}', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: value == null ? 'Add $label' : '$label added. Tap to replace.',
      child: GestureDetector(
        onTap: () => _pick(context),
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: context.isDark ? const Color(0xFF2C2C2E) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: value == null
                    ? Colors.grey.withValues(alpha: 0.35)
                    : AppColors.green,
                width: value == null ? 1 : 2,
              ),
            ),
            child: value == null
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 34, color: AppColors.blue),
                      const SizedBox(height: 8),
                      Text(label, textAlign: TextAlign.center),
                    ],
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.memory(value!.bytes, fit: BoxFit.cover),
                      const Positioned(
                        right: 8,
                        top: 8,
                        child: CircleAvatar(
                          radius: 13,
                          backgroundColor: AppColors.green,
                          child: Icon(Icons.check_rounded, size: 16, color: Colors.white),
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
