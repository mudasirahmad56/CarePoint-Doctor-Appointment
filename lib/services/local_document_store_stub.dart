import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// Web/non-IO local medical document store backed by `SharedPreferences`.
class PlatformLocalDocumentStore {
  static const _metaPrefix = 'carepoint_local_docs_meta_';
  static const _dataPrefix = 'carepoint_local_doc_b64_';
  static const int maxWebBytes = 1500 * 1024;

  PlatformLocalDocumentStore({this.directoryOverride});

  final Object? directoryOverride;

  static String _metaKey(String uid) => '$_metaPrefix${uid.trim()}';
  static String _dataKey(String uid, String docId) =>
      '$_dataPrefix${uid.trim()}_$docId';

  Future<List<Map<String, dynamic>>> loadRecords(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_metaKey(uid));
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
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
    if (bytes.lengthInBytes > maxWebBytes) {
      throw StateError(
        'File exceeds browser local storage limit (1.5 MB). Choose a smaller image.',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final okData = await prefs.setString(
      _dataKey(uid, docId),
      base64Encode(bytes),
    );
    if (!okData) {
      throw StateError('Could not save medical record locally.');
    }

    final record = <String, dynamic>{
      'id': docId,
      'uid': uid.trim(),
      'title': title.trim(),
      'category': category.trim(),
      'notes': notes.trim(),
      'appointmentId': appointmentId?.trim() ?? '',
      'localPath': '',
      'sizeBytes': bytes.lengthInBytes,
      'createdAtMillis': DateTime.now().millisecondsSinceEpoch,
    };

    final existing = await loadRecords(uid);
    existing.insert(0, record);
    await prefs.setString(_metaKey(uid), jsonEncode(existing));
    return record;
  }

  Future<Uint8List?> readBytes(String uid, Map<String, dynamic> record) async {
    final docId = record['id']?.toString() ?? '';
    if (docId.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_dataKey(uid, docId));
    if (encoded == null || encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteDocument(String uid, String docId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_dataKey(uid, docId));
    final existing = await loadRecords(uid);
    existing.removeWhere((item) => item['id'] == docId);
    await prefs.setString(_metaKey(uid), jsonEncode(existing));
  }
}
