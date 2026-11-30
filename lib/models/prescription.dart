import 'package:cloud_firestore/cloud_firestore.dart';

class PrescriptionMedication {
  final String name;
  final String dosage;
  final String frequency;
  final String duration;

  const PrescriptionMedication({
    required this.name,
    required this.dosage,
    required this.frequency,
    required this.duration,
  });

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'dosage': dosage.trim(),
        'frequency': frequency.trim(),
        'duration': duration.trim(),
      };

  factory PrescriptionMedication.fromMap(Map<String, dynamic> data) {
    return PrescriptionMedication(
      name: data['name']?.toString().trim() ?? '',
      dosage: data['dosage']?.toString().trim() ?? '',
      frequency: data['frequency']?.toString().trim() ?? '',
      duration: data['duration']?.toString().trim() ?? '',
    );
  }
}

/// Digital prescription issued by an assigned doctor for an appointment.
class Prescription {
  final String id;
  final String appointmentId;
  final String patientId;
  final String patientName;
  final String doctorId;
  final String doctorName;
  final String doctorSpecialty;
  final String diagnosis;
  final List<PrescriptionMedication> medications;
  final String advice;
  final String followUpDate;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const Prescription({
    required this.id,
    required this.appointmentId,
    required this.patientId,
    required this.patientName,
    required this.doctorId,
    required this.doctorName,
    required this.doctorSpecialty,
    required this.diagnosis,
    required this.medications,
    this.advice = '',
    this.followUpDate = '',
    this.createdAt,
    this.updatedAt,
  });

  factory Prescription.fromFirestore(String id, Map<String, dynamic> data) {
    final medsRaw = data['medications'];
    final meds = medsRaw is List
        ? medsRaw
            .whereType<Map>()
            .map(
              (m) => PrescriptionMedication.fromMap(
                Map<String, dynamic>.from(m),
              ),
            )
            .where((m) => m.name.isNotEmpty)
            .toList()
        : <PrescriptionMedication>[];

    final createdRaw = data['createdAt'];
    final updatedRaw = data['updatedAt'];

    return Prescription(
      id: id,
      appointmentId: data['appointmentId']?.toString() ?? id,
      patientId: data['patientId']?.toString() ?? '',
      patientName: data['patientName']?.toString() ?? 'Patient',
      doctorId: data['doctorId']?.toString() ?? '',
      doctorName: data['doctorName']?.toString() ?? 'Doctor',
      doctorSpecialty: data['doctorSpecialty']?.toString() ?? '',
      diagnosis: data['diagnosis']?.toString() ?? '',
      medications: meds,
      advice: data['advice']?.toString() ?? '',
      followUpDate: data['followUpDate']?.toString() ?? '',
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
      updatedAt: updatedRaw is Timestamp ? updatedRaw.toDate() : null,
    );
  }
}
