import 'package:flutter/material.dart';

import '../../models/appointment.dart';
import '../../models/prescription.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/carepoint_animations.dart';
import '../../widgets/carepoint_widgets.dart';
import 'medical_records_screen.dart';

class PrescriptionEditorScreen extends StatefulWidget {
  final AppointmentRecord appointment;
  final FirestoreService firestoreService;

  const PrescriptionEditorScreen({
    super.key,
    required this.appointment,
    required this.firestoreService,
  });

  @override
  State<PrescriptionEditorScreen> createState() =>
      _PrescriptionEditorScreenState();
}

class _PrescriptionEditorScreenState extends State<PrescriptionEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _diagnosisController = TextEditingController();
  final _adviceController = TextEditingController();
  final _followUpController = TextEditingController();
  final List<_MedicationControllers> _medRows = [];
  bool _loadedExisting = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _medRows.add(_MedicationControllers());
  }

  @override
  void dispose() {
    _diagnosisController.dispose();
    _adviceController.dispose();
    _followUpController.dispose();
    for (final row in _medRows) {
      row.dispose();
    }
    super.dispose();
  }

  void _populateIfAvailable(Prescription? existing) {
    if (_loadedExisting || existing == null) return;
    _loadedExisting = true;
    _diagnosisController.text = existing.diagnosis;
    _adviceController.text = existing.advice;
    _followUpController.text = existing.followUpDate;
    if (existing.medications.isNotEmpty) {
      for (final row in _medRows) {
        row.dispose();
      }
      _medRows.clear();
      for (final med in existing.medications) {
        _medRows.add(
          _MedicationControllers(
            name: med.name,
            dosage: med.dosage,
            frequency: med.frequency,
            duration: med.duration,
          ),
        );
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final medications = _medRows
        .map(
          (r) => PrescriptionMedication(
            name: r.name.text,
            dosage: r.dosage.text,
            frequency: r.frequency.text,
            duration: r.duration.text,
          ),
        )
        .where((m) => m.name.trim().isNotEmpty)
        .toList();

    if (medications.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one medication.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.firestoreService.savePrescription(
        appointment: widget.appointment,
        diagnosis: _diagnosisController.text,
        medications: medications,
        advice: _adviceController.text,
        followUpDate: _followUpController.text,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Digital prescription saved.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save prescription: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Digital Prescription')),
      body: StreamBuilder<Prescription?>(
        stream: widget.firestoreService.streamPrescription(
          widget.appointment.id,
        ),
        builder: (context, snapshot) {
          _populateIfAvailable(snapshot.data);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Patient: ${widget.appointment.patientName}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${ScheduleHelper.formatReadableDate(widget.appointment.appointmentDate)} • ${widget.appointment.appointmentTime}',
                              style: const TextStyle(color: AppTheme.mutedText),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _diagnosisController,
                      decoration: const InputDecoration(
                        labelText: 'Diagnosis / Clinical Assessment',
                        prefixIcon: Icon(Icons.medical_information_outlined),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Please enter diagnosis'
                          : null,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Medications',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkText,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            setState(
                              () => _medRows.add(_MedicationControllers()),
                            );
                          },
                          icon: const Icon(Icons.add),
                          label: const Text('Add Medicine'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...List.generate(_medRows.length, (i) {
                      final row = _medRows[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Medication #${i + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (_medRows.length > 1)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: AppTheme.errorRed,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          final removed = _medRows.removeAt(i);
                                          removed.dispose();
                                        });
                                      },
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: row.name,
                                decoration: const InputDecoration(
                                  labelText: 'Medicine Name',
                                  hintText: 'e.g. Paracetamol 500mg',
                                ),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? 'Enter medicine name'
                                    : null,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: row.dosage,
                                      decoration: const InputDecoration(
                                        labelText: 'Dosage',
                                        hintText: 'e.g. 1 tablet',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: row.frequency,
                                      decoration: const InputDecoration(
                                        labelText: 'Frequency',
                                        hintText: 'e.g. Twice daily',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: row.duration,
                                decoration: const InputDecoration(
                                  labelText: 'Duration',
                                  hintText: 'e.g. 5 days after meals',
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _adviceController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Doctor Advice / Instructions (Optional)',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _followUpController,
                      decoration: const InputDecoration(
                        labelText: 'Follow-up Note / Date (Optional)',
                        hintText: 'e.g. Review after 7 days',
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save_outlined),
                        label: const Text('Save & Send Prescription'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MedicationControllers {
  final TextEditingController name;
  final TextEditingController dosage;
  final TextEditingController frequency;
  final TextEditingController duration;

  _MedicationControllers({
    String name = '',
    String dosage = '',
    String frequency = '',
    String duration = '',
  }) : name = TextEditingController(text: name),
       dosage = TextEditingController(text: dosage),
       frequency = TextEditingController(text: frequency),
       duration = TextEditingController(text: duration);

  void dispose() {
    name.dispose();
    dosage.dispose();
    frequency.dispose();
    duration.dispose();
  }
}

class PrescriptionViewScreen extends StatelessWidget {
  final String appointmentId;
  final FirestoreService firestoreService;

  const PrescriptionViewScreen({
    super.key,
    required this.appointmentId,
    required this.firestoreService,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Digital Prescription')),
      body: StreamBuilder<Prescription?>(
        stream: firestoreService.streamPrescription(appointmentId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: EmptyStateCard(
                  icon: Icons.lock_outline_rounded,
                  title: 'Unable to load prescription',
                  message:
                      'This prescription could not be loaded. Check your account access and connection, then try again.\n${snapshot.error}',
                ),
              ),
            );
          }
          final pres = snapshot.data;
          if (pres == null) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: EmptyStateCard(
                  icon: Icons.description_outlined,
                  title: 'No prescription yet',
                  message: 'Your doctor has not added a digital prescription for this appointment yet.',
                ),
              ),
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [_PrescriptionDetailCard(prescription: pres)],
              ),
            ),
          );
        },
      ),
    );
  }
}

class PatientPrescriptionsScreen extends StatelessWidget {
  final String patientId;
  final FirestoreService firestoreService;

  const PatientPrescriptionsScreen({
    super.key,
    required this.patientId,
    required this.firestoreService,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Prescriptions'),
        actions: [
          Tooltip(
            message: 'Medical files saved on this device only. Digital prescriptions remain in Firestore.',
            child: TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                CarePointPageRoute(
                  builder: (_) => MedicalRecordsScreen(uid: patientId),
                ),
              ),
              icon: const Icon(Icons.folder_shared_outlined, size: 18),
              label: const Text('Local files'),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: StreamBuilder<List<Prescription>>(
        stream: firestoreService.streamPatientPrescriptions(patientId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const ListCardSkeleton(count: 3);
          }
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: EmptyStateCard(
                  icon: Icons.lock_outline_rounded,
                  title: 'Unable to load prescriptions',
                  message:
                      'Your digital prescriptions could not be loaded. This is not an empty prescription list.\n${snapshot.error}',
                ),
              ),
            );
          }

          final list = snapshot.data ?? const <Prescription>[];
          if (list.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: EmptyStateCard(
                  icon: Icons.medication_outlined,
                  title: 'No prescriptions yet',
                  message: 'Digital prescriptions issued after accepted doctor visits will appear here.',
                ),
              ),
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: list.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _PrescriptionDetailCard(prescription: list[index]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PrescriptionDetailCard extends StatelessWidget {
  final Prescription prescription;

  const _PrescriptionDetailCard({required this.prescription});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppTheme.lightGreen,
                  child: Icon(
                    Icons.medical_information,
                    color: AppTheme.primaryGreen,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prescription.doctorName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        prescription.doctorSpecialty,
                        style: const TextStyle(
                          color: AppTheme.primaryGreen,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (prescription.createdAt != null)
                  Text(
                    ScheduleHelper.formatReadableDate(prescription.createdAt!),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.mutedText,
                    ),
                  ),
              ],
            ),
            const Divider(height: 22),
            const Text(
              'Diagnosis',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 4),
            Text(prescription.diagnosis),
            const SizedBox(height: 14),
            const Text(
              'Prescribed Medications',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 8),
            ...prescription.medications.map(
              (m) => Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.backgroundColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (m.dosage.isNotEmpty) 'Dosage: ${m.dosage}',
                        if (m.frequency.isNotEmpty) m.frequency,
                        if (m.duration.isNotEmpty) m.duration,
                      ].join(' • '),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (prescription.advice.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'Clinical Advice',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(prescription.advice),
            ],
            if (prescription.followUpDate.isNotEmpty) ...[
              const SizedBox(height: 10),
              InfoRow(
                icon: Icons.event_repeat,
                label: 'Follow-up',
                value: prescription.followUpDate,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
