import 'package:cloud_firestore/cloud_firestore.dart';

/// Verified patient review for a doctor's appointment stored in `reviews/{appointmentId}`.
class DoctorReview {
  final String id;
  final String appointmentId;
  final String doctorId;
  final String patientId;
  final String patientName;
  final int rating;
  final String comment;
  final DateTime? createdAt;

  const DoctorReview({
    required this.id,
    required this.appointmentId,
    required this.doctorId,
    required this.patientId,
    required this.patientName,
    required this.rating,
    this.comment = '',
    this.createdAt,
  });

  factory DoctorReview.fromFirestore(String id, Map<String, dynamic> data) {
    final ratingRaw = data['rating'];
    final ratingVal = ratingRaw is num ? ratingRaw.toInt().clamp(1, 5) : 5;
    final createdRaw = data['createdAt'];

    return DoctorReview(
      id: id,
      appointmentId: data['appointmentId']?.toString() ?? id,
      doctorId: data['doctorId']?.toString() ?? '',
      patientId: data['patientId']?.toString() ?? '',
      patientName: data['patientName']?.toString() ?? 'Patient',
      rating: ratingVal,
      comment: data['comment']?.toString() ?? '',
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
    );
  }
}
