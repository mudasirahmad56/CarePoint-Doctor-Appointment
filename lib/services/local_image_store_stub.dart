import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// Web/non-IO local profile image store backed by browser-local
/// [SharedPreferences] (`localStorage`). Never uses cloud storage or Firestore.
class PlatformLocalImageStore {
  static const _webPrefix = 'carepoint_local_profile_b64_';
  static const int maxWebBytes = 1500 * 1024; // ~1.5 MB for browser storage

  PlatformLocalImageStore({this.directoryOverride});

  final Object? directoryOverride;

  static String _keyFor(String uid) => '$_webPrefix${uid.trim()}';

  Future<void> saveBytes(String uid, Uint8List bytes) async {
    if (bytes.lengthInBytes > maxWebBytes) {
      throw StateError(
        'Image is too large for browser local storage. Please choose a smaller photo.',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(_keyFor(uid), base64Encode(bytes));
    if (!saved) {
      throw StateError('Could not persist the local profile picture.');
    }
  }

  Future<Uint8List?> loadBytes(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_keyFor(uid));
    if (encoded == null || encoded.isEmpty) return null;
    try {
      final decoded = base64Decode(encoded);
      if (decoded.isEmpty) {
        await prefs.remove(_keyFor(uid));
        return null;
      }
      return decoded;
    } catch (_) {
      await prefs.remove(_keyFor(uid));
      return null;
    }
  }

  Future<String?> loadPath(String uid) async => null;

  Future<void> delete(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyFor(uid));
  }
}
