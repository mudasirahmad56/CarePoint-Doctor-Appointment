import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/formatters.dart';

/// Appointment record stored in `appointments/{id}`.
class AppointmentRecord {
  final String id;
  final String patientId;
  final String patientName;
  final String patientEmail;
  final String patientPhone;
  final String doctorId;
  final String doctorName;
  final String doctorSpecialty;
  final String doctorHospital;
  final String doctorCity;
  final String clinicPhone;
  final String rawFee;
  final DateTime appointmentDate;
  final String dateKey;
  final String appointmentTime;
  final String status;
  final String notes;
  final String rejectionReason;
  final String cancellationReason;
  final String cancelledBy;
  final String paymentStatus;
  final String paymentMethod;
  final String paymentReference;
  final String paidAmount;
  final DateTime? paidAt;
  final String collectedBy;
  final String slotId;
  final bool hasPrescription;
  final bool hasReview;
  final String rescheduledFrom;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const AppointmentRecord({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.patientEmail,
    this.patientPhone = '',
    required this.doctorId,
    required this.doctorName,
    required this.doctorSpecialty,
    this.doctorHospital = '',
    this.doctorCity = '',
    this.clinicPhone = '',
    this.rawFee = '',
    required this.appointmentDate,
    required this.dateKey,
    required this.appointmentTime,
    required this.status,
    this.notes = '',
    this.rejectionReason = '',
    this.cancellationReason = '',
    this.cancelledBy = '',
    this.paymentStatus = 'unpaid',
    this.paymentMethod = '',
    this.paymentReference = '',
    this.paidAmount = '',
    this.paidAt,
    this.collectedBy = '',
    this.slotId = '',
    this.hasPrescription = false,
    this.hasReview = false,
    this.rescheduledFrom = '',
    this.createdAt,
    this.updatedAt,
  });

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';
  bool get isCompleted => status == 'completed';
  bool get isHistory => isRejected || isCancelled || isCompleted || isPastDate;

  bool get isPastDate {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final apptDay = DateTime(
      appointmentDate.year,
      appointmentDate.month,
      appointmentDate.day,
    );
    return apptDay.isBefore(today);
  }

  bool get isPaid => paymentStatus.toLowerCase() == 'paid';

  /// Patients can cancel or reschedule pending or upcoming accepted appointments.
  bool get canPatientCancel => isPending || (isAccepted && !isPastDate);

  bool get canPatientReschedule => isPending || (isAccepted && !isPastDate);

  /// Patients can leave a review on accepted or completed appointments (1 per appointment).
  bool get canPatientReview => (isAccepted || isCompleted) && !hasReview;

  String toReceiptText() {
    final clinic = doctorHospital.isNotEmpty
        ? (doctorCity.isNotEmpty
              ? '$doctorHospital, $doctorCity'
              : doctorHospital)
        : 'Clinic';
    final paymentLabel = isPaid
        ? 'Paid${paymentMethod.isNotEmpty ? ' ($paymentMethod)' : ''}'
        : 'Pay at Clinic (Fee settled directly at clinic desk)';
    final refLine = paymentReference.isNotEmpty
        ? 'Payment Reference: $paymentReference\n'
        : '';
    final paidAmtLine = paidAmount.isNotEmpty
        ? 'Amount Recorded: ${FeeHelper.formatFee(paidAmount)}\n'
        : '';
    return 'CarePoint Appointment Receipt\n'
        '--------------------------------\n'
        'Appointment ID: $id\n'
        'Status: ${status.toUpperCase()}\n'
        'Patient: $patientName ($patientEmail)\n'
        'Doctor: $doctorName ($doctorSpecialty)\n'
        'Clinic: $clinic\n'
        'Date: ${ScheduleHelper.formatReadableDate(appointmentDate)}\n'
        'Time: $appointmentTime\n'
        'Consultation Fee: $formattedFee\n'
        'Payment Status: $paymentLabel\n'
        '$paidAmtLine$refLine';
  }

  /// True if the appointment is today or within the next 48 hours and active.
  bool get isUpcomingSoon {
    if (!isPending && !isAccepted) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final apptDay = DateTime(
      appointmentDate.year,
      appointmentDate.month,
      appointmentDate.day,
    );
    final diffDays = apptDay.difference(today).inDays;
    return diffDays >= 0 && diffDays <= 2;
  }

  bool get hasFee => FeeHelper.hasValidFee(rawFee);
  String get formattedFee => FeeHelper.formatFee(rawFee);

  factory AppointmentRecord.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    final dateRaw = data['appointmentDate'];
    final date = dateRaw is Timestamp ? dateRaw.toDate() : DateTime.now();
    final createdRaw = data['createdAt'];
    final updatedRaw = data['updatedAt'];
    final paidAtRaw = data['paidAt'];

    return AppointmentRecord(
      id: id,
      patientId: _str(data['patientId']),
      patientName: _str(data['patientName'], fallback: 'Patient'),
      patientEmail: _str(data['patientEmail'], fallback: 'Email not available'),
      patientPhone: _str(data['patientPhone']),
      doctorId: _str(data['doctorId']),
      doctorName: _str(data['doctorName'], fallback: 'Doctor'),
      doctorSpecialty: _str(data['doctorSpecialty'], fallback: 'Specialist'),
      doctorHospital: _str(data['doctorHospital']),
      doctorCity: _str(data['doctorCity']),
      clinicPhone: _str(data['clinicPhone']),
      rawFee: data['fee']?.toString() ?? '',
      appointmentDate: date,
      dateKey: _str(data['dateKey'], fallback: ScheduleHelper.toDateKey(date)),
      appointmentTime: _str(data['appointmentTime'], fallback: 'Not specified'),
      status: _str(data['status'], fallback: 'pending').toLowerCase(),
      notes: _str(data['notes']),
      rejectionReason: _str(data['rejectionReason']),
      cancellationReason: _str(data['cancellationReason']),
      cancelledBy: _str(data['cancelledBy']),
      paymentStatus: _str(data['paymentStatus'], fallback: 'unpaid'),
      paymentMethod: _str(data['paymentMethod']),
      paymentReference: _str(data['paymentReference']),
      paidAmount: data['paidAmount']?.toString().trim() ?? '',
      paidAt: paidAtRaw is Timestamp ? paidAtRaw.toDate() : null,
      collectedBy: _str(data['collectedBy']),
      slotId: _str(data['slotId']),
      hasPrescription: data['hasPrescription'] is bool
          ? data['hasPrescription'] as bool
          : false,
      hasReview: data['hasReview'] is bool ? data['hasReview'] as bool : false,
      rescheduledFrom: _str(data['rescheduledFrom']),
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
      updatedAt: updatedRaw is Timestamp ? updatedRaw.toDate() : null,
    );
  }

  static String _str(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}
