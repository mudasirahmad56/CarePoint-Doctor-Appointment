import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Native device-local profile image store using `path_provider` app documents
/// directory and `SharedPreferences` path persistence.
class PlatformLocalImageStore {
  static const _pathPrefix = 'carepoint_local_profile_path_';

  PlatformLocalImageStore({this.directoryOverride});

  final Directory? directoryOverride;

  static String _keyFor(String uid) => '$_pathPrefix${uid.trim()}';

  static String _sanitizeUid(String uid) =>
      uid.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<Directory> _resolveFolder() async {
    final base = directoryOverride ?? await getApplicationDocumentsDirectory();
    final folder = Directory(
      '${base.path}${Platform.pathSeparator}carepoint_profiles',
    );
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    return folder;
  }

  Future<void> saveBytes(String uid, Uint8List bytes) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _keyFor(uid);
    final previousPath = prefs.getString(key);

    final folder = await _resolveFolder();
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final fileName = 'profile_${_sanitizeUid(uid)}_$timestamp.jpg';
    final targetFile = File('${folder.path}${Platform.pathSeparator}$fileName');
    await targetFile.writeAsBytes(bytes, flush: true);

    try {
      final saved = await prefs.setString(key, targetFile.path);
      if (!saved) {
        throw StateError('Could not persist the local profile image path.');
      }
    } catch (_) {
      try {
        await targetFile.delete();
      } catch (_) {
        // Preserve the previous photo if the new path could not be saved.
      }
      rethrow;
    }

    if (previousPath != null &&
        previousPath.isNotEmpty &&
        previousPath != targetFile.path) {
      try {
        final oldFile = File(previousPath);
        if (await oldFile.exists()) {
          await oldFile.delete();
        }
      } catch (_) {
        // Non-fatal cleanup error.
      }
    }
  }

  Future<String?> loadPath(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _keyFor(uid);
    final path = prefs.getString(key);
    if (path == null || path.isEmpty) return null;

    final file = File(path);
    if (!await file.exists()) {
      await prefs.remove(key);
      return null;
    }
    return path;
  }

  Future<Uint8List?> loadBytes(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _keyFor(uid);
    final path = await loadPath(uid);
    if (path == null) return null;

    try {
      final bytes = await File(path).readAsBytes();
      if (bytes.isEmpty) {
        await prefs.remove(key);
        return null;
      }
      return bytes;
    } catch (_) {
      await prefs.remove(key);
      return null;
    }
  }

  Future<void> delete(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _keyFor(uid);
    final path = prefs.getString(key);
    await prefs.remove(key);

    if (path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // Ignore missing/locked file errors cleanly during deletion.
      }
    }
  }
}
