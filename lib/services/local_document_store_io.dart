import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Native device-local store for medical reports, lab scans, and prescription
/// images using `path_provider` app documents storage and `SharedPreferences`.
class PlatformLocalDocumentStore {
  static const _metaPrefix = 'carepoint_local_docs_meta_';

  PlatformLocalDocumentStore({this.directoryOverride});

  final Directory? directoryOverride;

  static String _metaKey(String uid) => '$_metaPrefix${uid.trim()}';

  static String _sanitize(String input) =>
      input.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<Directory> _resolveFolder(String uid) async {
    final base = directoryOverride ?? await getApplicationDocumentsDirectory();
    final folder = Directory(
      '${base.path}${Platform.pathSeparator}carepoint_documents${Platform.pathSeparator}${_sanitize(uid)}',
    );
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    return folder;
  }

  Future<List<Map<String, dynamic>>> loadRecords(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_metaKey(uid));
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final records = <Map<String, dynamic>>[];
      var dirty = false;
      for (final item in decoded) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final path = map['localPath']?.toString() ?? '';
        if (path.isNotEmpty && await File(path).exists()) {
          records.add(map);
        } else {
          dirty = true;
        }
      }
      if (dirty) {
        await prefs.setString(_metaKey(uid), jsonEncode(records));
      }
      return records;
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>> saveDocument({
    required String uid,
    required String docId,
    required String title,
    required String category,
    required String notes,
    required Uint8List bytes,
    String? appointmentId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final folder = await _resolveFolder(uid);
    final fileName = 'record_${_sanitize(docId)}.jpg';
    final file = File('${folder.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);

    final record = <String, dynamic>{
      'id': docId,
      'uid': uid.trim(),
      'title': title.trim(),
      'category': category.trim(),
      'notes': notes.trim(),
      'appointmentId': appointmentId?.trim() ?? '',
      'localPath': file.path,
      'sizeBytes': bytes.lengthInBytes,
      'createdAtMillis': DateTime.now().millisecondsSinceEpoch,
    };

    try {
      final existing = await loadRecords(uid);
      existing.insert(0, record);
      final ok = await prefs.setString(_metaKey(uid), jsonEncode(existing));
      if (!ok) {
        throw StateError('Could not save local medical record metadata.');
      }
      return record;
    } catch (_) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
      rethrow;
    }
  }

  Future<Uint8List?> readBytes(String uid, Map<String, dynamic> record) async {
    final path = record['localPath']?.toString() ?? '';
    if (path.isEmpty) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    try {
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteDocument(String uid, String docId) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await loadRecords(uid);
    final remaining = <Map<String, dynamic>>[];

    for (final item in existing) {
      if (item['id'] == docId) {
        final path = item['localPath']?.toString() ?? '';
        if (path.isNotEmpty) {
          try {
            final f = File(path);
            if (await f.exists()) await f.delete();
          } catch (_) {}
        }
      } else {
        remaining.add(item);
      }
    }

    await prefs.setString(_metaKey(uid), jsonEncode(remaining));
  }
}
