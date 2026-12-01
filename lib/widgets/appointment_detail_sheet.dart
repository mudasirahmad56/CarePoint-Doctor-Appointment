import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/appointment.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/phone_launcher.dart';
import 'carepoint_widgets.dart';

/// Shared modal bottom sheet displaying complete appointment information and role actions.
class AppointmentDetailSheet extends StatelessWidget {
  final AppointmentRecord appointment;
  final bool isDoctorView;
  final bool isAdminView;
  final VoidCallback? onCancel;
  final VoidCallback? onReschedule;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onMarkCompleted;
  final VoidCallback? onViewPrescription;
  final VoidCallback? onEditPrescription;
  final VoidCallback? onWriteReview;

  const AppointmentDetailSheet({
    super.key,
    required this.appointment,
    this.isDoctorView = false,
    this.isAdminView = false,
    this.onCancel,
    this.onReschedule,
    this.onAccept,
    this.onReject,
    this.onMarkCompleted,
    this.onViewPrescription,
    this.onEditPrescription,
    this.onWriteReview,
  });

  static Future<void> show(
    BuildContext context, {
    required AppointmentRecord appointment,
    bool isDoctorView = false,
    bool isAdminView = false,
    VoidCallback? onCancel,
    VoidCallback? onReschedule,
    VoidCallback? onAccept,
    VoidCallback? onReject,
    VoidCallback? onMarkCompleted,
    VoidCallback? onViewPrescription,
    VoidCallback? onEditPrescription,
    VoidCallback? onWriteReview,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AppointmentDetailSheet(
        appointment: appointment,
        isDoctorView: isDoctorView,
        isAdminView: isAdminView,
        onCancel: onCancel,
        onReschedule: onReschedule,
        onAccept: onAccept,
        onReject: onReject,
        onMarkCompleted: onMarkCompleted,
        onViewPrescription: onViewPrescription,
        onEditPrescription: onEditPrescription,
        onWriteReview: onWriteReview,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clinicLabel = appointment.doctorHospital.isNotEmpty
        ? appointment.doctorHospital
        : appointment.doctorName;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          22,
          16,
          22,
          22 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.borderColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Appointment Details',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkText,
                      ),
                    ),
                  ),
                  StatusBadge(status: appointment.status),
                ],
              ),
              const SizedBox(height: 18),
              if (isDoctorView || isAdminView) ...[
                const Text(
                  'PATIENT INFORMATION',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                    color: AppTheme.mutedText,
                  ),
                ),
                const SizedBox(height: 10),
                InfoRow(
                  icon: Icons.person_outline,
                  label: 'Name',
                  value: appointment.patientName,
                ),
                InfoRow(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: appointment.patientEmail,
                ),
                InfoRow(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: appointment.patientPhone.isEmpty
                      ? 'Not provided'
                      : appointment.patientPhone,
                  trailing: appointment.patientPhone.isNotEmpty
                      ? IconButton(
                          tooltip: 'Call patient',
                          icon: const Icon(
                            Icons.call,
                            size: 19,
                            color: AppTheme.primaryBlue,
                          ),
                          onPressed: () => ContactDialer.callClinic(
                            context,
                            phoneNumber: appointment.patientPhone,
                            clinicOrDoctorName: appointment.patientName,
                          ),
                        )
                      : null,
                ),
                const Divider(height: 24),
              ],
              const Text(
                'DOCTOR & CLINIC',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                  color: AppTheme.mutedText,
                ),
              ),
              const SizedBox(height: 10),
              InfoRow(
                icon: Icons.medical_services_outlined,
                label: 'Doctor',
                value: appointment.doctorName,
              ),
              InfoRow(
                icon: Icons.category_outlined,
                label: 'Specialty',
                value: appointment.doctorSpecialty,
              ),
              if (appointment.doctorHospital.isNotEmpty)
                InfoRow(
                  icon: Icons.local_hospital_outlined,
                  label: 'Hospital',
                  value: appointment.doctorCity.isNotEmpty
                      ? '${appointment.doctorHospital}, ${appointment.doctorCity}'
                      : appointment.doctorHospital,
                ),
              InfoRow(
                icon: Icons.phone_in_talk_outlined,
                label: 'Clinic Phone',
                value: appointment.clinicPhone.isEmpty
                    ? 'Not provided'
                    : appointment.clinicPhone,
                trailing: TextButton(
                  onPressed: () => ContactDialer.callClinic(
                    context,
                    phoneNumber: appointment.clinicPhone,
                    clinicOrDoctorName: clinicLabel,
                  ),
                  child: const Text('Contact'),
                ),
              ),
              const Divider(height: 24),
              const Text(
                'SCHEDULE & FEE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                  color: AppTheme.mutedText,
                ),
              ),
              const SizedBox(height: 10),
              InfoRow(
                icon: Icons.calendar_today_outlined,
                label: 'Date',
                value: ScheduleHelper.formatReadableDate(
                  appointment.appointmentDate,
                ),
              ),
              InfoRow(
                icon: Icons.access_time_outlined,
                label: 'Time',
                value: appointment.appointmentTime,
              ),
              InfoRow(
                icon: Icons.payments_outlined,
                label: 'Fee',
                value: appointment.formattedFee,
              ),
              InfoRow(
                icon: Icons.receipt_long_outlined,
                label: 'Payment',
                value: appointment.paymentStatus == 'paid'
                    ? 'Paid online'
                    : 'Pay at clinic (Online payments not configured)',
              ),
              if (appointment.rescheduledFrom.isNotEmpty)
                InfoRow(
                  icon: Icons.update,
                  label: 'Rescheduled',
                  value: 'From ${appointment.rescheduledFrom}',
                ),
              if (appointment.notes.isNotEmpty)
                InfoRow(
                  icon: Icons.notes_outlined,
                  label: 'Notes',
                  value: appointment.notes,
                ),
              if (appointment.rejectionReason.isNotEmpty)
                InfoRow(
                  icon: Icons.info_outline,
                  label: 'Rejection Note',
                  value: appointment.rejectionReason,
                ),
              if (appointment.cancellationReason.isNotEmpty)
                InfoRow(
                  icon: Icons.cancel_outlined,
                  label: 'Cancel Reason',
                  value: appointment.cancellationReason,
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: appointment.toReceiptText()),
                    );
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Appointment receipt copied to clipboard.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Copy Appointment Receipt'),
                ),
              ),
              const SizedBox(height: 6),
              if (onMarkCompleted != null) ...[
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onMarkCompleted!();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.completedTeal,
                    ),
                    icon: const Icon(Icons.task_alt),
                    label: const Text('Mark Consultation Completed'),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (onEditPrescription != null) ...[
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onEditPrescription!();
                    },
                    icon: const Icon(Icons.description_outlined),
                    label: Text(
                      appointment.hasPrescription
                          ? 'Update Digital Prescription'
                          : 'Issue Digital Prescription',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (onViewPrescription != null &&
                  appointment.hasPrescription) ...[
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(context);
                      onViewPrescription!();
                    },
                    icon: const Icon(Icons.medication_outlined),
                    label: const Text('View Digital Prescription'),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (onWriteReview != null && appointment.canPatientReview) ...[
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onWriteReview!();
                    },
                    icon: const Icon(
                      Icons.star_outline_rounded,
                      color: AppTheme.starAmber,
                    ),
                    label: const Text('Rate & Review Doctor'),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (onAccept != null && onReject != null)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          onAccept!();
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.successGreen,
                        ),
                        icon: const Icon(Icons.check),
                        label: const Text('Accept'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          onReject!();
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                        ),
                        icon: const Icon(Icons.close),
                        label: const Text('Reject'),
                      ),
                    ),
                  ],
                ),
              if (onReschedule != null || onCancel != null)
                Row(
                  children: [
                    if (onReschedule != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            onReschedule!();
                          },
                          icon: const Icon(Icons.update),
                          label: const Text('Reschedule'),
                        ),
                      ),
                    if (onReschedule != null && onCancel != null)
                      const SizedBox(width: 10),
                    if (onCancel != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            onCancel!();
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.errorRed,
                            side: const BorderSide(color: AppTheme.errorRed),
                          ),
                          icon: const Icon(Icons.cancel_outlined),
                          label: const Text('Cancel'),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
