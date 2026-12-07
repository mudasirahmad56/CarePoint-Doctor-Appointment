import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'local_document_store_stub.dart'
    if (dart.library.io) 'local_document_store_io.dart';

export 'local_document_store_stub.dart'
    if (dart.library.io) 'local_document_store_io.dart';

/// Metadata for a medical report, lab scan, or prescription copy stored locally on device.
class LocalMedicalDocument {
  final String id;
  final String uid;
  final String title;
  final String category;
  final String notes;
  final String appointmentId;
  final String localPath;
  final int sizeBytes;
  final DateTime createdAt;

  const LocalMedicalDocument({
    required this.id,
    required this.uid,
    required this.title,
    required this.category,
    this.notes = '',
    this.appointmentId = '',
    this.localPath = '',
    this.sizeBytes = 0,
    required this.createdAt,
  });

  factory LocalMedicalDocument.fromMap(Map<String, dynamic> map) {
    final millis = map['createdAtMillis'] is num
        ? (map['createdAtMillis'] as num).toInt()
        : DateTime.now().millisecondsSinceEpoch;
    return LocalMedicalDocument(
      id: map['id']?.toString() ?? '',
      uid: map['uid']?.toString() ?? '',
      title: map['title']?.toString() ?? 'Medical Document',
      category: map['category']?.toString() ?? 'Other',
      notes: map['notes']?.toString() ?? '',
      appointmentId: map['appointmentId']?.toString() ?? '',
      localPath: map['localPath']?.toString() ?? '',
      sizeBytes: map['sizeBytes'] is num
          ? (map['sizeBytes'] as num).toInt()
          : 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(millis),
    );
  }
}

/// Device-local medical document service (lab reports, prescription images,
/// scans). Never uploads files to Firebase Storage or stores binary blobs in Firestore.
class LocalDocumentService {
  static const int maxDocumentBytes = 3 * 1024 * 1024;
  static final ValueNotifier<int> revisionNotifier = ValueNotifier<int>(0);

  LocalDocumentService({
    FirebaseAuth? auth,
    ImagePicker? picker,
    PlatformLocalDocumentStore? store,
    this.pickImageOverride,
  }) : _authOverride = auth,
       _pickerOverride = picker,
       _storeOverride = store;

  final FirebaseAuth? _authOverride;
  final ImagePicker? _pickerOverride;
  final PlatformLocalDocumentStore? _storeOverride;
  final Future<Uint8List?> Function(ImageSource source)? pickImageOverride;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  ImagePicker get _picker => _pickerOverride ?? ImagePicker();
  PlatformLocalDocumentStore get _store =>
      _storeOverride ?? PlatformLocalDocumentStore();

  void _ensureOwner(String uid) {
    User? user;
    try {
      user = _auth.currentUser;
    } catch (_) {
      user = null;
    }
    if (user != null && user.uid != uid.trim()) {
      throw Exception(
        'Unauthorized: you can only manage your own local medical files.',
      );
    }
  }

  Future<Uint8List?> pickDocumentImage(ImageSource source) async {
    if (pickImageOverride != null) {
      return pickImageOverride!(source);
    }
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) {
        throw Exception('Selected file is empty.');
      }
      if (bytes.lengthInBytes > maxDocumentBytes) {
        throw Exception(
          'Selected image is larger than 3 MB. Please choose a smaller image.',
        );
      }
      return bytes;
    } on PlatformException catch (e) {
      throw Exception(e.message ?? 'Could not access ${source.name}.');
    }
  }

  Future<List<LocalMedicalDocument>> listDocuments(String uid) async {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) return [];
    final raw = await _store.loadRecords(trimmed);
    return raw.map(LocalMedicalDocument.fromMap).toList();
  }

  Future<LocalMedicalDocument> saveDocument({
    required String uid,
    required String title,
    required String category,
    required Uint8List bytes,
    String notes = '',
    String appointmentId = '',
  }) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty) {
      throw Exception('User session unavailable.');
    }
    _ensureOwner(trimmedUid);
    if (title.trim().isEmpty) {
      throw Exception('Please enter a document title.');
    }
    if (bytes.isEmpty || bytes.lengthInBytes > maxDocumentBytes) {
      throw Exception('Document file must be between 1 byte and 3 MB.');
    }

    final docId = '${DateTime.now().microsecondsSinceEpoch}';
    final map = await _store.saveDocument(
      uid: trimmedUid,
      docId: docId,
      title: title,
      category: category,
      notes: notes,
      bytes: bytes,
      appointmentId: appointmentId,
    );
    revisionNotifier.value++;
    return LocalMedicalDocument.fromMap(map);
  }

  Future<Uint8List?> readDocumentBytes(LocalMedicalDocument document) {
    return _store.readBytes(document.uid, {
      'id': document.id,
      'localPath': document.localPath,
    });
  }

  Future<void> deleteDocument({
    required String uid,
    required String docId,
  }) async {
    final trimmed = uid.trim();
    _ensureOwner(trimmed);
    await _store.deleteDocument(trimmed, docId);
    revisionNotifier.value++;
  }
}
