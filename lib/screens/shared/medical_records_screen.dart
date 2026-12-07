import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/local_document_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/carepoint_animations.dart';
import '../../widgets/carepoint_widgets.dart';

/// Device-local Medical Records & Document Vault screen.
///
/// Lab reports, scanned prescriptions, and clinic receipts are saved securely
/// inside this device's private storage without requiring Firebase Storage.
class MedicalRecordsScreen extends StatefulWidget {
  final String uid;
  final LocalDocumentService? documentService;

  const MedicalRecordsScreen({
    super.key,
    required this.uid,
    this.documentService,
  });

  @override
  State<MedicalRecordsScreen> createState() => _MedicalRecordsScreenState();
}

class _MedicalRecordsScreenState extends State<MedicalRecordsScreen> {
  late final LocalDocumentService _docService =
      widget.documentService ?? LocalDocumentService();

  bool _loading = true;
  String _selectedCategory = 'All';
  List<LocalMedicalDocument> _documents = [];

  static const _categories = [
    'All',
    'Lab Report',
    'Prescription',
    'Imaging',
    'Receipt',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    LocalDocumentService.revisionNotifier.addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    LocalDocumentService.revisionNotifier.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final list = await _docService.listDocuments(widget.uid);
    if (!mounted) return;
    setState(() {
      _documents = list;
      _loading = false;
    });
  }

  Future<void> _addRecordFlow() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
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
                      'Add Medical Document',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkText,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Files are stored locally on this device only',
                      style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                    ),
                  ],
                ),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.lightGreen,
                  child: Icon(
                    Icons.photo_camera_outlined,
                    color: AppTheme.primaryGreen,
                  ),
                ),
                title: const Text('Capture Document Photo'),
                subtitle: const Text('Photograph a lab report or prescription'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.lightGreen,
                  child: Icon(
                    Icons.photo_library_outlined,
                    color: AppTheme.primaryGreen,
                  ),
                ),
                title: const Text('Choose from Gallery'),
                subtitle: const Text('Import an image from this device'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || source == null) return;

    try {
      final bytes = await _docService.pickDocumentImage(source);
      if (!mounted || bytes == null) return;

      final metadata = await _promptDocumentDetails(bytes);
      if (!mounted || metadata == null) return;

      await _docService.saveDocument(
        uid: widget.uid,
        title: metadata.$1,
        category: metadata.$2,
        notes: metadata.$3,
        bytes: bytes,
      );

      if (!mounted) return;
      CarePointFeedback.showSuccess(
        context,
        'Medical document saved locally on this device.',
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      CarePointFeedback.showError(
        context,
        e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<(String, String, String)?> _promptDocumentDetails(
    Uint8List bytes,
  ) async {
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String category = 'Lab Report';

    final confirmed = await showCarePointDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Save Local Medical Record'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 130,
                    width: double.infinity,
                    child: Image.memory(bytes, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Document Title',
                    hintText: 'e.g. Blood CBC Report',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Please enter a title'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: _categories
                      .where((c) => c != 'All')
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) category = v;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Optional)',
                    hintText: 'Lab name or doctor remarks',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Save Locally'),
          ),
        ],
      ),
    );

    final result = confirmed == true
        ? (titleCtrl.text.trim(), category, notesCtrl.text.trim())
        : null;
    titleCtrl.dispose();
    notesCtrl.dispose();
    return result;
  }

  Future<void> _previewDocument(LocalMedicalDocument doc) async {
    final bytes = await _docService.readDocumentBytes(doc);
    if (!mounted) return;

    await showCarePointDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(doc.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.lightGreen,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${doc.category} • Stored on this device',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryGreen,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (bytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Image file could not be found on this device.'),
                ),
              if (doc.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(doc.notes),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorRed),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await _docService.deleteDocument(uid: doc.uid, docId: doc.id);
              if (mounted) {
                CarePointFeedback.showInfo(
                  context,
                  'Removed local medical record.',
                );
                await _refresh();
              }
            },
            child: const Text('Delete'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _selectedCategory == 'All'
        ? _documents
        : _documents.where((d) => d.category == _selectedCategory).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Medical Files on This Device')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addRecordFlow,
        backgroundColor: AppTheme.primaryGreen,
        foregroundColor: AppTheme.white,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: const Text('Add Record'),
      ),
      body: _loading
          ? const ListCardSkeleton(count: 3)
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.lightGreen,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppTheme.primaryGreen.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.folder_shared_outlined,
                            color: AppTheme.primaryGreen,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Saved locally on this device only (zero cloud storage fees). Back up important reports separately.',
                              style: TextStyle(fontSize: 12.5, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _categories.map((cat) {
                          final selected = _selectedCategory == cat;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(cat),
                              selected: selected,
                              onSelected: (_) =>
                                  setState(() => _selectedCategory = cat),
                              selectedColor: AppTheme.lightGreen,
                              labelStyle: TextStyle(
                                color: selected
                                    ? AppTheme.primaryGreen
                                    : AppTheme.darkText,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (visible.isEmpty)
                      EmptyStateCard(
                        icon: Icons.medical_information_outlined,
                        title: _documents.isEmpty
                            ? 'No medical records yet'
                            : 'No records in $_selectedCategory',
                        message: 'Store lab reports, X-rays, or prescription photos locally on this device for quick clinic access.',
                        action: FilledButton.icon(
                          onPressed: _addRecordFlow,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add First Record'),
                        ),
                      )
                    else
                      ...visible.asMap().entries.map((entry) {
                        final doc = entry.value;
                        final kb = (doc.sizeBytes / 1024).toStringAsFixed(0);
                        return StaggeredFadeSlide(
                          index: entry.key,
                          child: Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              onTap: () => _previewDocument(doc),
                              contentPadding: const EdgeInsets.all(14),
                              leading: const CircleAvatar(
                                backgroundColor: AppTheme.lightGreen,
                                child: Icon(
                                  Icons.description_outlined,
                                  color: AppTheme.primaryGreen,
                                ),
                              ),
                              title: Text(
                                doc.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.darkText,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${doc.category} • $kb KB • ${ScheduleHelper.formatReadableDate(doc.createdAt)}'
                                  '${doc.notes.isNotEmpty ? '\n${doc.notes}' : ''}',
                                ),
                              ),
                              trailing: const Icon(
                                Icons.chevron_right_rounded,
                                color: AppTheme.mutedText,
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
    );
  }
}
