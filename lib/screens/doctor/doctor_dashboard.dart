import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/app_notification.dart';
import '../../models/appointment.dart';
import '../../models/doctor.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../utils/phone_launcher.dart';
import '../../widgets/appointment_detail_sheet.dart';
import '../../widgets/carepoint_widgets.dart';
import '../shared/notifications_screen.dart';
import '../shared/prescription_screens.dart';

class DoctorDashboard extends StatefulWidget {
  final FirestoreService? firestoreService;

  const DoctorDashboard({super.key, this.firestoreService});

  @override
  State<DoctorDashboard> createState() => _DoctorDashboardState();
}

class _DoctorDashboardState extends State<DoctorDashboard> {
  int _selectedSection = 0; // 0: Pending, 1: Accepted, 2: Rejected, 3: History, 4: Schedule
  final Set<String> _processingIds = {};

  late final FirestoreService _service =
      widget.firestoreService ?? FirestoreService();

  Future<void> _handleDecision(
    AppointmentRecord appointment,
    String newStatus,
  ) async {
    String reason = '';
    if (newStatus == 'rejected') {
      final controller = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Reject Appointment?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Reject request from ${appointment.patientName} on ${ScheduleHelper.formatReadableDate(appointment.appointmentDate)} at ${appointment.appointmentTime}?',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  hintText: 'e.g. Clinic closed during this hour',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Back'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      reason = controller.text;
      controller.dispose();
      if (confirmed != true) return;
    }

    setState(() => _processingIds.add(appointment.id));
    try {
      await _service.updateAppointmentStatusByDoctor(
        appointment: appointment,
        newStatus: newStatus,
        rejectionReason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus == 'accepted'
                ? 'Appointment accepted.'
                : 'Appointment rejected and slot released.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(appointment.id));
      }
    }
  }

  void _openPrescriptionEditor(AppointmentRecord appt) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrescriptionEditorScreen(
          appointment: appt,
          firestoreService: _service,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Doctor Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          StreamBuilder<List<AppNotification>>(
            stream: _service.streamNotifications(user.uid),
            builder: (context, notifSnap) {
              final unread = (notifSnap.data ?? const [])
                  .where((n) => !n.isRead)
                  .length;
              return IconButton(
                tooltip: 'Notifications',
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.notifications_none),
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NotificationsScreen(
                      userId: user.uid,
                      firestoreService: _service,
                    ),
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _service.streamDoctorDoc(user.uid),
        builder: (context, doctorSnapshot) {
          if (doctorSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (doctorSnapshot.hasError) {
            return const Center(
              child: Text('Unable to load doctor information.'),
            );
          }

          final doctor = Doctor.fromFirestore(
            user.uid,
            doctorSnapshot.data?.data() ?? const {},
          );

          return StreamBuilder<List<AppointmentRecord>>(
            stream: _service.streamDoctorAppointments(user.uid),
            builder: (context, appointmentSnapshot) {
              if (appointmentSnapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Unable to load appointments:\n${appointmentSnapshot.error}',
                    ),
                  ),
                );
              }
              if (appointmentSnapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final all = appointmentSnapshot.data ?? const <AppointmentRecord>[];
              final pending = all.where((a) => a.isPending).toList();
              final accepted =
                  all.where((a) => a.isAccepted && !a.isPastDate).toList();
              final rejected = all.where((a) => a.isRejected).toList();
              final history = all.where((a) => !a.isPending).toList();
              final upcomingSoon =
                  accepted.where((a) => a.isUpcomingSoon).toList();

              if (_selectedSection == 4) {
                return _DoctorScheduleProfileTab(
                  doctor: doctor,
                  firestoreService: _service,
                );
              }

              final List<AppointmentRecord> visible;
              final String sectionTitle;
              switch (_selectedSection) {
                case 1:
                  visible = accepted;
                  sectionTitle = 'Accepted Appointments';
                  break;
                case 2:
                  visible = rejected;
                  sectionTitle = 'Rejected Appointments';
                  break;
                case 3:
                  visible = history;
                  sectionTitle = 'Appointment History';
                  break;
                case 0:
                default:
                  visible = pending;
                  sectionTitle = 'Pending Appointments';
                  break;
              }

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      _DoctorHeaderCard(
                        doctor: doctor,
                        pendingCount: pending.length,
                        acceptedCount: accepted.length,
                      ),
                      if (upcomingSoon.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.softBlueSurface,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.alarm_on_rounded,
                                color: AppTheme.primaryBlue,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${upcomingSoon.length} upcoming accepted appointment(s) within the next 48 hours. Next: ${upcomingSoon.first.patientName} on ${ScheduleHelper.formatReadableDate(upcomingSoon.first.appointmentDate)} at ${upcomingSoon.first.appointmentTime}.',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            sectionTitle,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkText,
                            ),
                          ),
                          Text(
                            '${visible.length} total',
                            style: const TextStyle(
                              color: AppTheme.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (visible.isEmpty)
                        EmptyStateCard(
                          icon: Icons.calendar_today_outlined,
                          title: 'No $sectionTitle',
                          message: _selectedSection == 0
                              ? 'New patient appointment requests will appear here.'
                              : 'No records found in this section.',
                        )
                      else
                        ...visible.map(
                          (appt) => _DoctorAppointmentCard(
                            appointment: appt,
                            isProcessing: _processingIds.contains(appt.id),
                            onTap: () => AppointmentDetailSheet.show(
                              context,
                              appointment: appt,
                              isDoctorView: true,
                              onAccept: appt.isPending
                                  ? () => _handleDecision(appt, 'accepted')
                                  : null,
                              onReject: appt.isPending
                                  ? () => _handleDecision(appt, 'rejected')
                                  : null,
                              onEditPrescription: appt.isAccepted
                                  ? () => _openPrescriptionEditor(appt)
                                  : null,
                            ),
                            onAccept: appt.isPending
                                ? () => _handleDecision(appt, 'accepted')
                                : null,
                            onReject: appt.isPending
                                ? () => _handleDecision(appt, 'rejected')
                                : null,
                            onPrescription: appt.isAccepted
                                ? () => _openPrescriptionEditor(appt)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedSection,
        onDestinationSelected: (i) => setState(() => _selectedSection = i),
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.primaryBlue.withValues(alpha: 0.12),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.pending_actions_outlined),
            selectedIcon: Icon(Icons.pending_actions),
            label: 'Pending',
          ),
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline),
            selectedIcon: Icon(Icons.check_circle),
            label: 'Accepted',
          ),
          NavigationDestination(
            icon: Icon(Icons.cancel_outlined),
            selectedIcon: Icon(Icons.cancel),
            label: 'Rejected',
          ),
          NavigationDestination(
            icon: Icon(Icons.history),
            selectedIcon: Icon(Icons.history),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: 'Schedule',
          ),
        ],
      ),
    );
  }
}

class _DoctorHeaderCard extends StatelessWidget {
  final Doctor doctor;
  final int pendingCount;
  final int acceptedCount;

  const _DoctorHeaderCard({
    required this.doctor,
    required this.pendingCount,
    required this.acceptedCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryDarkBlue, AppTheme.primaryLightBlue],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.medical_services_rounded,
                color: Colors.white,
                size: 36,
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  doctor.formattedFee,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Welcome, ${doctor.name}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${doctor.specialty}${doctor.hospital.isNotEmpty ? ' • ${doctor.hospital}' : ''}',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _HeaderStatPill(label: 'Pending', value: '$pendingCount'),
              _HeaderStatPill(label: 'Upcoming Accepted', value: '$acceptedCount'),
              _HeaderStatPill(label: 'Rating', value: doctor.rating),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderStatPill extends StatelessWidget {
  final String label;
  final String value;

  const _HeaderStatPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _DoctorAppointmentCard extends StatelessWidget {
  final AppointmentRecord appointment;
  final bool isProcessing;
  final VoidCallback onTap;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onPrescription;

  const _DoctorAppointmentCard({
    required this.appointment,
    required this.isProcessing,
    required this.onTap,
    this.onAccept,
    this.onReject,
    this.onPrescription,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: AppTheme.softBlueSurface,
                    child: Icon(Icons.person, color: AppTheme.primaryBlue),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          appointment.patientName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.darkText,
                          ),
                        ),
                        Text(
                          appointment.patientEmail,
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(status: appointment.status),
                ],
              ),
              const Divider(height: 22),
              InfoRow(
                icon: Icons.phone_outlined,
                label: 'Patient Phone',
                value: appointment.patientPhone.isEmpty
                    ? 'Not provided'
                    : appointment.patientPhone,
                trailing: appointment.patientPhone.isNotEmpty
                    ? IconButton(
                        tooltip: 'Call patient',
                        icon: const Icon(
                          Icons.call,
                          size: 18,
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
              if (appointment.notes.isNotEmpty)
                InfoRow(
                  icon: Icons.notes_outlined,
                  label: 'Visit Notes',
                  value: appointment.notes,
                ),
              if (onPrescription != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: onPrescription,
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: Text(
                      appointment.hasPrescription
                          ? 'Edit Digital Prescription'
                          : 'Issue Digital Prescription',
                    ),
                  ),
                ),
              ],
              if (onAccept != null && onReject != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: isProcessing ? null : onAccept,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.successGreen,
                        ),
                        icon: isProcessing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: const Text('Accept'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: isProcessing ? null : onReject,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                          side: const BorderSide(color: AppTheme.errorRed),
                        ),
                        icon: const Icon(Icons.close),
                        label: const Text('Reject'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DoctorScheduleProfileTab extends StatefulWidget {
  final Doctor doctor;
  final FirestoreService firestoreService;

  const _DoctorScheduleProfileTab({
    required this.doctor,
    required this.firestoreService,
  });

  @override
  State<_DoctorScheduleProfileTab> createState() =>
      _DoctorScheduleProfileTabState();
}

class _DoctorScheduleProfileTabState extends State<_DoctorScheduleProfileTab> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _specialtyController;
  late final TextEditingController _qualificationController;
  late final TextEditingController _hospitalController;
  late final TextEditingController _cityController;
  late final TextEditingController _clinicPhoneController;
  late final TextEditingController _clinicAddressController;
  late final TextEditingController _experienceController;
  late final TextEditingController _feeController;
  late final TextEditingController _bioController;

  late Set<String> _selectedDays;
  late Set<String> _selectedSlots;
  late Set<String> _blockedDates;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.doctor.name);
    _specialtyController = TextEditingController(text: widget.doctor.specialty);
    _qualificationController =
        TextEditingController(text: widget.doctor.qualification);
    _hospitalController = TextEditingController(text: widget.doctor.hospital);
    _cityController = TextEditingController(text: widget.doctor.city);
    _clinicPhoneController =
        TextEditingController(text: widget.doctor.clinicPhone);
    _clinicAddressController =
        TextEditingController(text: widget.doctor.clinicAddress);
    _experienceController =
        TextEditingController(text: widget.doctor.experience);
    _feeController = TextEditingController(text: widget.doctor.rawFee);
    _bioController = TextEditingController(text: widget.doctor.bio);
    _selectedDays = widget.doctor.availableDays.toSet();
    _selectedSlots = widget.doctor.availableTimeSlots.toSet();
    _blockedDates = widget.doctor.blockedDates.toSet();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _specialtyController.dispose();
    _qualificationController.dispose();
    _hospitalController.dispose();
    _cityController.dispose();
    _clinicPhoneController.dispose();
    _clinicAddressController.dispose();
    _experienceController.dispose();
    _feeController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _addBlockedDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 180)),
    );
    if (picked == null) return;
    setState(() {
      _blockedDates.add(ScheduleHelper.toDateKey(picked));
    });
  }

  Future<void> _saveAll() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one working day.')),
      );
      return;
    }
    if (_selectedSlots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one time slot.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final orderedDays = ScheduleHelper.allWeekdays
          .where((d) => _selectedDays.contains(d))
          .toList();
      final orderedSlots = ScheduleHelper.masterTimeSlots
          .where((s) => _selectedSlots.contains(s))
          .toList();
      final sortedBlocked = _blockedDates.toList()..sort();

      await widget.firestoreService.updateDoctorProfile(
        doctorUid: widget.doctor.id,
        name: _nameController.text,
        specialty: _specialtyController.text,
        qualification: _qualificationController.text,
        hospital: _hospitalController.text,
        city: _cityController.text,
        clinicPhone: _clinicPhoneController.text,
        clinicAddress: _clinicAddressController.text,
        experience: _experienceController.text,
        fee: _feeController.text,
        bio: _bioController.text,
      );

      await widget.firestoreService.updateDoctorSchedule(
        doctorUid: widget.doctor.id,
        availableDays: orderedDays,
        availableTimeSlots: orderedSlots,
        blockedDates: sortedBlocked,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clinic profile & schedule saved.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sortedBlocked = _blockedDates.toList()..sort();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Schedule & Clinic Profile',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkText,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Configure your working days, time slots, leave dates, consultation fee, and clinic phone.',
                style: TextStyle(color: AppTheme.mutedText),
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Available Working Days',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ScheduleHelper.allWeekdays.map((day) {
                          final active = _selectedDays.contains(day);
                          return FilterChip(
                            label: Text(day),
                            selected: active,
                            selectedColor: AppTheme.softBlueSurface,
                            onSelected: (val) {
                              setState(() {
                                if (val) {
                                  _selectedDays.add(day);
                                } else {
                                  _selectedDays.remove(day);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Available Time Slots',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ScheduleHelper.masterTimeSlots.map((slot) {
                          final active = _selectedSlots.contains(slot);
                          return FilterChip(
                            label: Text(slot),
                            selected: active,
                            selectedColor: AppTheme.softBlueSurface,
                            onSelected: (val) {
                              setState(() {
                                if (val) {
                                  _selectedSlots.add(slot);
                                } else {
                                  _selectedSlots.remove(slot);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Availability Calendar (Blocked / Leave Dates)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addBlockedDate,
                            icon: const Icon(Icons.event_busy, size: 18),
                            label: const Text('Block Date'),
                          ),
                        ],
                      ),
                      if (sortedBlocked.isEmpty)
                        const Text(
                          'No specific leave dates blocked.',
                          style: TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 12.5,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: sortedBlocked.map((dateKey) {
                            return InputChip(
                              label: Text(dateKey),
                              onDeleted: () {
                                setState(() => _blockedDates.remove(dateKey));
                              },
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Clinic & Fee Information',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _nameController,
                        decoration:
                            const InputDecoration(labelText: 'Full Name'),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Name is required'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _specialtyController,
                        decoration:
                            const InputDecoration(labelText: 'Specialty'),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Specialty is required'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _qualificationController,
                        decoration:
                            const InputDecoration(labelText: 'Qualification'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _hospitalController,
                        decoration: const InputDecoration(
                          labelText: 'Hospital / Clinic',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _cityController,
                        decoration: const InputDecoration(labelText: 'City'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _clinicAddressController,
                        decoration:
                            const InputDecoration(labelText: 'Clinic Address'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _clinicPhoneController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Clinic Phone Number',
                          hintText: 'Used when patients tap Contact Clinic',
                        ),
                        validator: PhoneHelper.validateOptional,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _experienceController,
                        decoration:
                            const InputDecoration(labelText: 'Experience'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _feeController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Consultation Fee (PKR)',
                          hintText: 'Leave empty to show "Contact Clinic"',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          if (FeeHelper.parseNumericFee(v) == null) {
                            return 'Enter a valid amount or leave empty';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _bioController,
                        maxLines: 3,
                        decoration:
                            const InputDecoration(labelText: 'About / Bio'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: _saving ? null : _saveAll,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Save Schedule & Clinic Profile'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
