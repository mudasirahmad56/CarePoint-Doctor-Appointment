import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/profile_image_service.dart';
import '../theme/app_theme.dart';
import 'carepoint_widgets.dart';

enum _PhotoAction { camera, gallery, remove }

/// Unified profile avatar with Camera badge, photo source sheet (Camera,
/// Gallery, Remove), circular preview dialog, and device-local file persistence
/// across Patient, Doctor, and Admin profiles (zero Firebase Storage / Blaze).
class ProfilePhotoAvatar extends StatefulWidget {
  final String uid;
  final String initials;
  final String imageUrl;
  final double radius;
  final bool enabled;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color badgeBackgroundColor;
  final Color badgeIconColor;
  final ProfileImageService? imageService;
  final ValueChanged<bool>? onLocalPhotoChanged;

  const ProfilePhotoAvatar({
    super.key,
    required this.uid,
    required this.initials,
    this.imageUrl = '',
    this.radius = 36,
    this.enabled = true,
    this.backgroundColor = AppTheme.softBlueSurface,
    this.foregroundColor = AppTheme.primaryBlue,
    this.badgeBackgroundColor = AppTheme.surfaceColor,
    this.badgeIconColor = AppTheme.primaryBlue,
    this.imageService,
    this.onLocalPhotoChanged,
  });

  @override
  State<ProfilePhotoAvatar> createState() => _ProfilePhotoAvatarState();
}

class _ProfilePhotoAvatarState extends State<ProfilePhotoAvatar> {
  late final ProfileImageService _imageService =
      widget.imageService ?? ProfileImageService();

  bool _busy = false;
  Uint8List? _localBytes;

  bool get _hasLocalPhoto => _localBytes != null && _localBytes!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    ProfileImageService.revisionNotifier.addListener(_onRevision);
    _loadLocalPhoto();
  }

  @override
  void didUpdateWidget(covariant ProfilePhotoAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uid != oldWidget.uid && !_busy) {
      _loadLocalPhoto();
    }
  }

  @override
  void dispose() {
    ProfileImageService.revisionNotifier.removeListener(_onRevision);
    super.dispose();
  }

  void _onRevision() {
    if (!_busy) {
      _loadLocalPhoto();
    }
  }

  Future<void> _loadLocalPhoto() async {
    final uid = widget.uid.trim();
    if (uid.isEmpty) {
      if (mounted && _localBytes != null) {
        setState(() => _localBytes = null);
      }
      return;
    }

    final loaded = await _imageService.loadLocalProfileImage(uid);
    if (!mounted) return;
    setState(() => _localBytes = loaded);
  }

  Future<void> _openActionSheet() async {
    if (!widget.enabled || _busy) return;
    if (widget.uid.trim().isEmpty) {
      _showMessage('Account session not ready. Please try again.');
      return;
    }

    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppTheme.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profile Photo',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkText,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Stored locally on this device only',
                      style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                    ),
                  ],
                ),
              ),
              if (!kIsWeb)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppTheme.softBlueSurface,
                    child: Icon(
                      Icons.photo_camera_outlined,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                  title: const Text('Take Photo'),
                  subtitle: const Text('Capture and crop a new photo'),
                  onTap: () => Navigator.pop(sheetContext, _PhotoAction.camera),
                ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.softBlueSurface,
                  child: Icon(
                    Icons.photo_library_outlined,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                title: const Text('Choose from Gallery'),
                subtitle: const Text('Select and crop a picture from device'),
                onTap: () => Navigator.pop(sheetContext, _PhotoAction.gallery),
              ),
              if (_hasLocalPhoto)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.errorRed.withValues(alpha: 0.12),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppTheme.errorRed,
                    ),
                  ),
                  title: const Text(
                    'Remove Photo',
                    style: TextStyle(color: AppTheme.errorRed),
                  ),
                  subtitle: const Text(
                    'Delete local photo and show profile initials',
                  ),
                  onTap: () => Navigator.pop(sheetContext, _PhotoAction.remove),
                ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || action == null) return;

    switch (action) {
      case _PhotoAction.camera:
        await _pickPreviewAndSave(ImageSource.camera);
        break;
      case _PhotoAction.gallery:
        await _pickPreviewAndSave(ImageSource.gallery);
        break;
      case _PhotoAction.remove:
        await _removePhoto();
        break;
    }
  }

  Future<void> _pickPreviewAndSave(ImageSource source) async {
    try {
      final picked = await _imageService.pickAndCropImage(context, source);
      if (!mounted || picked == null) return;

      final confirmed = await _showPreviewDialog(picked);
      if (!mounted || confirmed != true) return;

      setState(() => _busy = true);

      await _imageService.saveLocalProfileImage(uid: widget.uid, image: picked);

      if (!mounted) return;
      setState(() => _localBytes = picked.bytes);
      widget.onLocalPhotoChanged?.call(true);
      _showMessage('Profile picture saved locally on this device.');
    } catch (e) {
      if (mounted) {
        _showMessage('$e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<bool?> _showPreviewDialog(PickedProfileImage image) {
    final sizeKb = (image.bytes.lengthInBytes / 1024).toStringAsFixed(0);
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Preview Local Profile Photo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.primaryBlue, width: 2.5),
              ),
              child: ClipOval(
                child: SizedBox(
                  width: 150,
                  height: 150,
                  child: Image.memory(
                    image.bytes,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        size: 48,
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Ready to save ($sizeKb KB)',
              style: const TextStyle(
                color: AppTheme.darkText,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Saved on this device only (not synced across devices).',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.save_alt_rounded, size: 18),
            label: const Text('Save Locally'),
          ),
        ],
      ),
    );
  }

  Future<void> _removePhoto() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove Local Profile Photo?'),
        content: const Text(
          'This removes the picture saved on this device and displays your initials instead.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (!mounted || confirm != true) return;

    setState(() => _busy = true);
    try {
      await _imageService.deleteLocalProfileImage(uid: widget.uid);
      if (!mounted) return;
      setState(() => _localBytes = null);
      widget.onLocalPhotoChanged?.call(false);
      _showMessage('Local profile picture removed from this device.');
    } catch (e) {
      if (mounted) {
        _showMessage('$e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final diameter = widget.radius * 2;
    return Semantics(
      button: widget.enabled,
      label: 'Change local profile picture',
      child: InkWell(
        onTap: widget.enabled && !_busy ? _openActionSheet : null,
        customBorder: const CircleBorder(),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.badgeBackgroundColor.withValues(alpha: 0.75),
                  width: 2,
                ),
              ),
              child: UserAvatar(
                initials: widget.initials,
                imageUrl: widget.imageUrl,
                localBytes: _localBytes,
                localUid: widget.uid,
                imageService: _imageService,
                radius: widget.radius,
                backgroundColor: widget.backgroundColor,
                foregroundColor: widget.foregroundColor,
                fontSize: widget.radius * 0.62,
              ),
            ),
            if (_busy)
              Container(
                width: diameter + 5,
                height: diameter + 5,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            if (widget.enabled && !_busy)
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: widget.badgeBackgroundColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.borderColor, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.darkText.withValues(alpha: 0.14),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: (widget.radius * 0.42).clamp(14.0, 18.0),
                    color: widget.badgeIconColor,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
