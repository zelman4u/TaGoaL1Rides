import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../data/services/api_client.dart';
import '../../../data/services/mobile_device_service.dart';
import '../theme/app_theme.dart';

final ImagePicker _sharedImagePicker = ImagePicker();

/// Requests Gallery/Camera permission on mobile, opens the native photo picker,
/// validates the selected clear photo, uploads it to `/api/uploads/image`,
/// and returns the stored `/uploads/...` URL.
Future<String?> pickAndUploadClearPhoto({
  required ApiClient api,
  required String purpose,
  ImageSource source = ImageSource.gallery,
}) async {
  await MobileDeviceService.instance.ensureMediaPermission(
    fromCamera: source == ImageSource.camera,
  );
  final file = await _sharedImagePicker.pickImage(
    source: source,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 88,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final nameLower = file.name.toLowerCase();
  final mime = nameLower.endsWith('.png')
      ? 'image/png'
      : (nameLower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
  return api.uploadImage(bytes: bytes, mimeType: mime, purpose: purpose);
}

/// Full-size photo inspection dialog so Admins (and users) can verify image clarity.
Future<void> showImageInspectionDialog(
  BuildContext context, {
  required String title,
  required String imageUrl,
  String? subtitle,
  Widget? actionButton,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: Colors.black.withValues(alpha: 0.56),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (ctx, _, _) {
      final maxImgH = (MediaQuery.sizeOf(ctx).height * 0.52).clamp(180.0, 380.0);
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppTheme.displayStyle(fontSize: 17)),
            if (subtitle != null && subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(subtitle, style: Theme.of(ctx).textTheme.bodySmall),
            ],
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: BrandImage(
                url: imageUrl,
                width: double.infinity,
                height: maxImgH,
                fit: BoxFit.contain,
                fallbackIcon: Icons.image_not_supported_outlined,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (actionButton != null) actionButton,
        ],
      );
    },
    transitionBuilder: (ctx, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}
