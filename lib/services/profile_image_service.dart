import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/app_theme.dart';
import 'local_image_store_stub.dart'
    if (dart.library.io) 'local_image_store_io.dart';

export 'local_image_store_stub.dart'
    if (dart.library.io) 'local_image_store_io.dart';

/// User-facing exception thrown during local profile image selection,
/// cropping, saving, or deletion.
class ProfileImageException implements Exception {
  final String message;

  const ProfileImageException(this.message);

  @override
  String toString() => message;
}

/// Selected & cropped profile image ready for preview and device-local saving.
class PickedProfileImage {
  final Uint8List bytes;
  final String mimeType;

  const PickedProfileImage({required this.bytes, this.mimeType = 'image/jpeg'});
}

/// Zero-budget, device-local profile image service.
///
/// Images are picked via `image_picker`, cropped/compressed via `image_cropper`,
/// and stored locally on the current device via `path_provider` +
/// `shared_preferences` (or `shared_preferences` base64 on Web).
/// Images are NOT uploaded to cloud storage or stored in Cloud Firestore.
class ProfileImageService {
  static const int maxLocalBytes = 2 * 1024 * 1024; // 2 MB compressed JPEG cap

  /// Global revision counter so all avatars on screen refresh immediately
  /// whenever any profile picture is saved or removed locally.
  static final ValueNotifier<int> revisionNotifier = ValueNotifier<int>(0);
  static final Map<String, Uint8List?> _memoryCache = {};

  ProfileImageService({
    FirebaseAuth? auth,
    ImagePicker? picker,
    ImageCropper? cropper,
    PlatformLocalImageStore? store,
    this.pickAndCropOverride,
    this.saveBytesOverride,
    this.loadBytesOverride,
    this.deleteOverride,
  }) : _authOverride = auth,
       _pickerOverride = picker,
       _cropperOverride = cropper,
       _storeOverride = store;

  final FirebaseAuth? _authOverride;
  final ImagePicker? _pickerOverride;
  final ImageCropper? _cropperOverride;
  final PlatformLocalImageStore? _storeOverride;

  final Future<PickedProfileImage?> Function(
    BuildContext context,
    ImageSource source,
  )?
  pickAndCropOverride;
  final Future<void> Function(String uid, Uint8List bytes)? saveBytesOverride;
  final Future<Uint8List?> Function(String uid)? loadBytesOverride;
  final Future<void> Function(String uid)? deleteOverride;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  ImagePicker get _picker => _pickerOverride ?? ImagePicker();
  ImageCropper get _cropper => _cropperOverride ?? ImageCropper();
  PlatformLocalImageStore get _store =>
      _storeOverride ?? PlatformLocalImageStore();

  /// Clears the in-memory cache (useful on sign-out or tests).
  static void clearMemoryCache([String? uid]) {
    if (uid != null && uid.trim().isNotEmpty) {
      _memoryCache.remove(uid.trim());
    } else {
      _memoryCache.clear();
    }
    revisionNotifier.value++;
  }

  /// Synchronously returns cached bytes if already loaded for [uid].
  Uint8List? getCachedBytes(String uid) {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) return null;
    return _memoryCache[trimmed];
  }

  /// Picks an image from [source], crops/resizes it for profile display, and
  /// returns JPEG bytes ready for preview and local save. Returns `null` if cancelled.
  Future<PickedProfileImage?> pickAndCropImage(
    BuildContext context,
    ImageSource source,
  ) async {
    if (pickAndCropOverride != null) {
      return pickAndCropOverride!(context, source);
    }

    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      throw ProfileImageException(_friendlyPickerError(e, source));
    } catch (e) {
      throw ProfileImageException('Unable to select image: $e');
    }

    if (picked == null) return null;

    if (context.mounted) {
      try {
        final cropped = await _cropper.cropImage(
          sourcePath: picked.path,
          maxWidth: 800,
          maxHeight: 800,
          aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
          compressFormat: ImageCompressFormat.jpg,
          compressQuality: 80,
          uiSettings: [
            AndroidUiSettings(
              toolbarTitle: 'Crop Profile Photo',
              toolbarColor: AppTheme.primaryBlue,
              toolbarWidgetColor: Colors.white,
              activeControlsWidgetColor: AppTheme.primaryBlue,
              cropStyle: CropStyle.circle,
              lockAspectRatio: true,
              hideBottomControls: false,
            ),
            IOSUiSettings(
              title: 'Crop Profile Photo',
              cropStyle: CropStyle.circle,
              aspectRatioLockEnabled: true,
              resetAspectRatioEnabled: false,
            ),
            WebUiSettings(
              context: context,
              presentStyle: WebPresentStyle.dialog,
              size: const CropperSize(width: 420, height: 420),
            ),
          ],
        );

        if (cropped == null) {
          return null;
        }

        final bytes = await cropped.readAsBytes();
        _validateBytes(bytes);
        return PickedProfileImage(bytes: bytes);
      } on UnimplementedError {
        // Fallback when cropper isn't implemented on current platform/tests.
      } on MissingPluginException {
        // Fallback when native cropper plugin isn't registered.
      } on PlatformException catch (e) {
        if (e.code == 'canceled' || e.code == 'cancelled') {
          return null;
        }
      }
    }

    final fallbackBytes = await picked.readAsBytes();
    _validateBytes(fallbackBytes);
    return PickedProfileImage(bytes: fallbackBytes);
  }

  void _validateBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const ProfileImageException('Selected image file is empty.');
    }
    if (bytes.lengthInBytes > maxLocalBytes) {
      throw const ProfileImageException(
        'Selected image is larger than 2 MB. Please choose a smaller photo.',
      );
    }
  }

  void _ensureOwner(String uid) {
    User? currentUser;
    try {
      currentUser = _auth.currentUser;
    } catch (_) {
      currentUser = null;
    }
    if (currentUser != null && currentUser.uid != uid) {
      throw const ProfileImageException(
        'Unauthorized: you can only modify your own local profile picture.',
      );
    }
  }

  /// Saves [image] locally for [uid] and refreshes all listening avatars.
  Future<void> saveLocalProfileImage({
    required String uid,
    required PickedProfileImage image,
  }) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) {
      throw const ProfileImageException(
        'User session not ready. Please sign in again.',
      );
    }
    _ensureOwner(trimmedUid);
    _validateBytes(image.bytes);

    try {
      if (saveBytesOverride != null) {
        await saveBytesOverride!(trimmedUid, image.bytes);
      } else {
        await _store.saveBytes(trimmedUid, image.bytes);
      }
      _memoryCache[trimmedUid] = image.bytes;
      revisionNotifier.value++;
    } catch (e) {
      if (e is ProfileImageException) rethrow;
      throw ProfileImageException('Could not save profile picture locally: $e');
    }
  }

  /// Loads the locally stored image bytes for [uid], returning `null` cleanly
  /// if none exists or the file was deleted from the device.
  Future<Uint8List?> loadLocalProfileImage(String uid) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) return null;

    if (loadBytesOverride != null) {
      final bytes = await loadBytesOverride!(trimmedUid);
      _memoryCache[trimmedUid] = bytes;
      return bytes;
    }

    try {
      final bytes = await _store.loadBytes(trimmedUid);
      _memoryCache[trimmedUid] = bytes;
      return bytes;
    } catch (_) {
      _memoryCache[trimmedUid] = null;
      return null;
    }
  }

  /// Deletes the locally stored profile picture for [uid].
  Future<void> deleteLocalProfileImage({required String uid}) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) {
      throw const ProfileImageException(
        'User session not ready. Please sign in again.',
      );
    }
    _ensureOwner(trimmedUid);

    try {
      if (deleteOverride != null) {
        await deleteOverride!(trimmedUid);
      } else {
        await _store.delete(trimmedUid);
      }
      _memoryCache[trimmedUid] = null;
      revisionNotifier.value++;
    } catch (e) {
      if (e is ProfileImageException) rethrow;
      throw ProfileImageException('Could not remove local profile photo: $e');
    }
  }

  String _friendlyPickerError(PlatformException e, ImageSource source) {
    final code = e.code.toLowerCase();
    if (code.contains('camera_access_denied') ||
        (code.contains('camera') && code.contains('denied'))) {
      return 'Camera permission was denied. Please enable Camera access in device settings.';
    }
    if (code.contains('photo_access_denied') ||
        code.contains('denied') ||
        code.contains('permission')) {
      return 'Gallery permission was denied. Please enable Photos access in device settings.';
    }
    if (kIsWeb && source == ImageSource.camera) {
      return 'Camera capture is unavailable in this browser. Please choose a photo from gallery.';
    }
    return e.message ?? 'Could not access ${source.name}.';
  }
}
